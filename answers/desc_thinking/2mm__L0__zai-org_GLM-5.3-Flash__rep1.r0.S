# mm2 - 2-step small matrix multiply
#   tmp = alpha * A * B   (A: ni x nk, B: nk x nj)
#   D   = beta*D + tmp*C  (C: nj x nl, D: ni x nl)
# AT&T syntax, System V AMD64 ABI, GNU assembler.
# Args: rdi=ni rsi=nj rdx=nk rcx=nl xmm0=alpha xmm1=beta r8=tmp r9=A,
#       stack: B C D (at 16(%rbp), 24(%rbp), 32(%rbp))
#
# Arithmetic order exactly matches the C reference:
#  - tmp[j] accumulates a_k = (alpha*A[i][k]) * B[k][j] summed over k = 0..nk-1
#  - D[j] *= beta, then accumulates tmp[i][k] * C[k][j] over k = 0..nj-1
# No FMA is used (separate mul/add) to preserve per-operation rounding.

    .text
    .globl mm2
    .type  mm2, @function
mm2:
    push  %rbp
    mov   %rsp, %rbp
    push  %rbx
    push  %r12
    push  %r13
    push  %r14
    push  %r15
    sub   $56, %rsp

    # Save arguments
    mov   %rdi, %r12                    # r12 = ni
    mov   %rsi, %r13                    # r13 = nj
    mov   %rdx, -48(%rbp)               # nk
    mov   %rcx, -56(%rbp)               # nl
    mov   %r8,  %r14                    # r14 = tmp
    mov   %r9,  -64(%rbp)               # A
    mov   16(%rbp), %rax
    mov   %rax, -72(%rbp)               # B
    mov   24(%rbp), %rax
    mov   %rax, -80(%rbp)               # C
    mov   32(%rbp), %r15                # r15 = D

    vmovapd %xmm0, %xmm8                # xmm8 = alpha (kept across whole run)
    vmovapd %xmm1, %xmm9                # xmm9 = beta  (kept across whole run)

    mov   -64(%rbp), %r9                # r9  = A base (phase 1)
    mov   -72(%rbp), %r8                # r8  = B base (phase 1)

    xor   %ebx, %ebx                    # i = 0
.Li1:
    cmp   %r12, %rbx
    jge   .Ldone1

    # r10 = row of tmp for row i
    mov   %rbx, %rax
    imul  %r13, %rax                    # i*nj
    lea   (%r14,%rax,8), %r10

    # Zero tmp row
    mov   %r10, %rax
    mov   %r13, %rcx                    # nj
    vpxor %ymm7, %ymm7, %ymm7
.Lz4:
    cmp   $4, %rcx
    jb    .Lzt
    vmovupd %ymm7, (%rax)
    add   $32, %rax
    sub   $4, %rcx
    jmp   .Lz4
.Lzt:
    test  %rcx, %rcx
    jz    .Lzend
    vmovsd %xmm7, (%rax)
    add   $8, %rax
    dec   %rcx
    jnz   .Lzt
.Lzend:

    # tmp row[j] += (alpha*A[i][k]) * B[k][j], for k = 0..nk-1
    xor   %edx, %edx                    # k = 0
.Lk1:
    cmp   -48(%rbp), %rdx
    jge   .Lkend1

    # scalar a = alpha * A[i*nk + k]
    mov   %rbx, %rax
    imul  -48(%rbp), %rax               # i*nk
    add   %rdx, %rax                    # + k
    vmulsd (%r9,%rax,8), %xmm8, %xmm2   # a = alpha * A[..]

    # Brow = B + k*nj
    mov   %rdx, %rax
    imul  %r13, %rax
    lea   (%r8,%rax,8), %r11

    # vector part: 4 doubles at a time
    mov   %r10, %rdi                    # tmp row pointer
    mov   %r11, %rsi                    # Brow pointer
    mov   %r13, %rcx
    and   $-4, %rcx
.Lv1:
    test  %rcx, %rcx
    jz    .Lvt1
    vmovupd (%rdi), %ymm0
    vmulpd  (%rsi), %ymm1, %ymm2        # ymm2 = a_bc * Brow
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    add   $32, %rdi
    add   $32, %rsi
    sub   $4, %rcx
    jmp   .Lv1
.Lvt1:
    # scalar tail: last nj & 3 columns
    mov   %r13, %rax
    and   $3, %rax
    jz    .Lkcont1
    mov   %r13, %rcx
    and   $-4, %rcx
    shl   $3, %rcx                      # vector-part byte offset in a row
    lea   (%r10,%rcx), %rdi             # tmp row tail pointer
    mov   %rdx, %rsi
    imul  %r13, %rsi                    # k*nj
    lea   (%r8,%rsi,8), %rsi            # Brow base
    add   %rcx, %rsi                    # Brow tail pointer
.Lst1:
    vmulsd (%rsi), %xmm2, %xmm3         # a * Brow[j]
    vaddsd (%rdi), %xmm3, %xmm4         # tmp[j] + a*Brow[j]
    vmovsd %xmm4, (%rdi)
    add   $8, %rdi
    add   $8, %rsi
    dec   %rax
    jnz   .Lst1
.Lkcont1:
    inc   %rdx
    jmp   .Lk1
.Lkend1:
    inc   %rbx
    jmp   .Li1
.Ldone1:

# ---------------------------------------------------------------
# Phase 2: D[i][j] = beta*D[i][j] + sum_k tmp[i][k] * C[k][j]
# ---------------------------------------------------------------
    mov   -80(%rbp), %r8                # r8 = C base (phase 2)

    xor   %ebx, %ebx                    # i = 0
.Li2:
    cmp   %r12, %rbx
    jge   .Ldone2

    # r10 = row i of D
    mov   %rbx, %rax
    imul  -56(%rbp), %rax               # i*nl
    lea   (%r15,%rax,8), %r10

    # D row *= beta
    vbroadcastsd %xmm9, %ymm1
    mov   %r10, %rdi
    mov   -56(%rbp), %rcx
    and   $-4, %rcx
.Lb4:
    test  %rcx, %rcx
    jz    .Lbt
    vmulpd  (%rdi), %ymm1, %ymm2
    vmovupd %ymm2, (%rdi)
    add   $32, %rdi
    sub   $4, %rcx
    jmp   .Lb4
.Lbt:
    mov   -56(%rbp), %rax
    and   $3, %rax
    jz    .Lbend
    mov   -56(%rbp), %rcx
    and   $-4, %rcx
    shl   $3, %rcx
    lea   (%r10,%rcx), %rdi             # D row tail pointer
.Lbst:
    vmulsd (%rdi), %xmm9, %xmm2
    vmovsd %xmm2, (%rdi)
    add   $8, %rdi
    dec   %rax
    jnz   .Lbst
.Lbend:

    # rsi = row i of tmp
    mov   %rbx, %rax
    imul  %r13, %rax                    # i*nj
    lea   (%r14,%rax,8), %rsi

    xor   %edx, %edx                    # k = 0
.Lk2:
    cmp   %r13, %rdx
    jge   .Lkend2

    vbroadcastsd (%rsi,%rdx,8), %ymm1   # broadcast tmp[i][k]

    # Crow = C + k*nl
    mov   %rdx, %rax
    imul  -56(%rbp), %rax               # k*nl
    lea   (%r8,%rax,8), %r11

    # vector part over columns
    mov   %r10, %rdi                    # D row pointer
    mov   -56(%rbp), %rcx
    and   $-4, %rcx
.Lv2:
    test  %rcx, %rcx
    jz    .Lvt2
    vmovupd (%rdi), %ymm0
    vmulpd  (%r11), %ymm1, %ymm2        # tmp[i][k] * Crow
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    add   $32, %rdi
    add   $32, %r11
    sub   $4, %rcx
    jmp   .Lv2
.Lvt2:
    # scalar tail: last nl & 3 columns
    mov   -56(%rbp), %rax
    and   $3, %rax
    jz    .Lkcont2
    mov   -56(%rbp), %rcx
    and   $-4, %rcx
    shl   $3, %rcx
    lea   (%r10,%rcx), %rdi             # D row tail pointer
    mov   %rdx, %r11
    imul  -56(%rbp), %r11               # k*nl
    lea   (%r8,%r11,8), %r11            # Crow base
    add   %rcx, %r11                    # Crow tail pointer
.Lst2:
    vmulsd (%r11), %xmm1, %xmm3         # tmp[i][k] * Crow[j]
    vaddsd (%rdi), %xmm3, %xmm4         # D[j] + product
    vmovsd %xmm4, (%rdi)
    add   $8, %rdi
    add   $8, %r11
    dec   %rax
    jnz   .Lst2
.Lkcont2:
    inc   %rdx
    jmp   .Lk2
.Lkend2:
    inc   %rbx
    jmp   .Li2
.Ldone2:

    add   $56, %rsp
    pop   %r15
    pop   %r14
    pop   %r13
    pop   %r12
    pop   %rbx
    pop   %rbp
    ret

    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
