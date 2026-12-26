# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# Computes:  s = A^T r   (m elements)     q = A p   (n elements)
# A is n x m, row-major: A[i*m + j].
#
# Strategy: for each row i, accumulate q[i] = dot(A[i,:], p) while at the
# same time updating s[j] += A[i][j] * r[i] in a single pass over the row.
# Vector kernel processes 4 doubles at a time, scalar FMA handles the tail.

    .text
    .globl bicg
    .type bicg, @function
bicg:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %rbx              # rbx = m
    mov %rsi, %rbp              # rbp = n (row loop counter)
    mov %rdx, %r12              # r12 = A (current row base, advances by m*8)
    mov %rcx, %r13              # r13 = s
    mov %r8,  %r14              # r14 = q
    mov %r9,  %r15              # r15 = p
    mov 56(%rsp), %r10          # r10 = r   (6 pushes + return address = 56)
    mov %r14, %r11              # r11 = q write cursor

    vpxor %xmm7, %xmm7, %xmm7   # zero constant

    # ---------- zero s (m doubles) ----------
    mov %r13, %rax
    mov %rbx, %r8
.Lzs_vec:
    cmp $4, %r8
    jl .Lzs_tail
    vmovupd %ymm7, (%rax)
    add $32, %rax
    sub $4, %r8
    jmp .Lzs_vec
.Lzs_tail:
    test %r8, %r8
    jz .Lzq
.Lzs_st:
    vmovsd %xmm7, (%rax)
    add $8, %rax
    dec %r8
    jnz .Lzs_st

    # ---------- zero q (n doubles) ----------
.Lzq:
    mov %r14, %rax
    mov %rsi, %r8               # rsi still holds n at this point
.Lzq_vec:
    cmp $4, %r8
    jl .Lzq_tail
    vmovupd %ymm7, (%rax)
    add $32, %rax
    sub $4, %r8
    jmp .Lzq_vec
.Lzq_tail:
    test %r8, %r8
    jz .Lmain
.Lzq_st:
    vmovsd %xmm7, (%rax)
    add $8, %rax
    dec %r8
    jnz .Lzq_st

    # ---------- main loop over rows ----------
.Lmain:
    movsd (%r10), %xmm5
    vbroadcastsd %xmm5, %ymm4   # ymm4 = r[i] broadcast to all lanes

    mov %r12, %rax              # rax = current row of A
    mov %r15, %rdx              # rdx = p cursor
    mov %r13, %rcx              # rcx = s cursor
    mov %rbx, %r8               # r8  = j counter (m)
    vxorpd %ymm0, %ymm0, %ymm0  # ymm0 = q[i] accumulator

.Lrow_vec:
    cmp $4, %r8
    jl .Lrow_tail
    vmovupd (%rax), %ymm1       # A[i][j..j+3]
    vmovupd (%rdx), %ymm2       # p[j..j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0    # acc += A * p
    vmovupd (%rcx), %ymm3       # s[j..j+3]
    vfmadd231pd %ymm4, %ymm1, %ymm3    # s += A * r[i]
    vmovupd %ymm3, (%rcx)
    add $32, %rax
    add $32, %rdx
    add $32, %rcx
    sub $4, %r8
    jmp .Lrow_vec

.Lrow_tail:
    test %r8, %r8
    jz .Lrow_done
.Lrow_scalar:
    vmovsd (%rax), %xmm1        # A[i][j]
    vmovsd (%rdx), %xmm2        # p[j]
    vfmadd231sd %xmm2, %xmm1, %xmm0    # acc += A * p
    vmovsd (%rcx), %xmm3        # s[j]
    vfmadd231sd %xmm4, %xmm1, %xmm3    # s[j] += A * r[i]
    vmovsd %xmm3, (%rcx)
    add $8, %rax
    add $8, %rdx
    add $8, %rcx
    dec %r8
    jnz .Lrow_scalar

.Lrow_done:
    # horizontal sum of ymm0 -> store into q[i]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm1  # [a0+a2, a1+a3]
    vhaddpd %xmm1, %xmm1, %xmm0 # lane0 = a0+a1+a2+a3
    vmovsd %xmm0, (%r11)

    add $8, %r11                # next q element
    add $8, %r10                # next r element
    mov %rbx, %rcx
    shl $3, %rcx
    add %rcx, %r12              # advance A to next row (m doubles)
    dec %rbp
    jnz .Lmain

    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size bicg, .-bicg
