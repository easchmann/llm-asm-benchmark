# mm2.S
#
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# Computes:
#   tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]      (tmp: ni x nj)
#   D[i][j]   = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]   (D: ni x nl)
#
# All matrices row-major. Uses AVX (no AVX-512). No external calls.

    .text
    .globl  mm2
    .type   mm2, @function

# Register allocation:
#   %rbx : walks rows of A (part 1), rows of tmp (part 2 inner)
#   %r12 : B base pointer
#   %rbp : C base pointer
#   %r13 : walks rows of tmp
#   %r14 : walks rows of D
#   %r15 : nj (persistent)
#   %rdi : row counter (ni)
#ymm4 : broadcast alpha, ymm5 : broadcast beta
#xmm6 : alpha scalar,  xmm7 : beta scalar
#ymm2 : broadcast A[i][k] / tmp[i][k], ymm3 : scratch / zero vector
# Stack locals (after prologue):
#   (%rsp) = ni, 8(%rsp) = nk, 16(%rsp) = nl, 24(%rsp) = alpha, 32(%rsp) = beta
# Stack args (entry %rsp + 8 is first stack arg; prologue displaces by 96):
#   B = 104(%rsp), C = 112(%rsp), D = 120(%rsp)

mm2:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $48, %rsp

    mov     %rdi, (%rsp)            # save ni
    mov     %rdx, 8(%rsp)           # save nk
    mov     %rcx, 16(%rsp)          # save nl
    vmovsd  %xmm0, 24(%rsp)         # alpha scalar
    vmovsd  %xmm1, 32(%rsp)         # beta scalar
    vbroadcastsd 24(%rsp), %ymm4   # alpha broadcast
    vbroadcastsd 32(%rsp), %ymm5   # beta broadcast
    vmovapd %xmm0, %xmm6           # alpha scalar copy
    vmovapd %xmm1, %xmm7           # beta scalar copy
    mov     %rsi, %r15              # r15 = nj
    mov     %r9,  %rbx              # A
    mov     104(%rsp), %r12         # B
    mov     112(%rsp), %rbp         # C
    mov     %r8,  %r13              # tmp
    mov     120(%rsp), %r14         # D

# ---------------- Part 1: tmp = alpha * A * B ----------------
.row1:
    vxorpd  %ymm3, %ymm3, %ymm3

    # zero current tmp row (nj doubles at %r13)
    mov     %r13, %rax
    mov     %r15, %rcx
.zvec:
    cmp     $4, %rcx
    jl      .ztail
    vmovupd %ymm3, (%rax)
    add     $32, %rax
    sub     $4, %rcx
    jmp     .zvec
.ztail:
    test    %rcx, %rcx
    jz      .zdone
    movq    $0, (%rax)
    add     $8, %rax
    dec     %rcx
    jmp     .ztail
.zdone:

    # k-loop: tmpRow[j] += A[i][k] * B[k][j]
    mov     8(%rsp), %rdx           # rdx = nk
    mov     %r12, %r9               # r9 = B (walks by rows inside loop)
.kloop:
    vbroadcastsd (%rbx), %ymm2     # ymm2 = A[i][k]
    add     $8, %rbx
    mov     %r13, %rax              # tmp row pointer
    mov     %r15, %rcx              # rcx = nj
.jvec:
    cmp     $4, %rcx
    jl      .jtail
    vmovupd (%rax), %ymm3
    vmulpd  (%r9), %ymm3, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rax)
    add     $32, %rax
    add     $32, %r9
    sub     $4, %rcx
    jmp     .jvec
.jtail:
    test    %rcx, %rcx
    jz      .jdone
    vmulsd  (%r9), %xmm2, %xmm3
    vaddsd  (%rax), %xmm3, %xmm3
    vmovsd  %xmm3, (%rax)
    add     $8, %rax
    add     $8, %r9
    dec     %rcx
    jmp     .jtail
.jdone:
    dec     %rdx
    jnz     .kloop
    # %r9 has advanced by nk*nj doubles; %rbx now at start of next A row.

    # scale tmp row by alpha
    mov     %r13, %rax
    mov     %r15, %rcx
.svec:
    cmp     $4, %rcx
    jl      .stail
    vmovupd (%rax), %ymm3
    vmulpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rax)
    add     $32, %rax
    sub     $4, %rcx
    jmp     .svec
.stail:
    test    %rcx, %rcx
    jz      .sdone
    vmulsd  (%rax), %xmm6, %xmm3
    vmovsd  %xmm3, (%rax)
    add     $8, %rax
    dec     %rcx
    jmp     .stail
.sdone:
    lea     (%r13,%r15,8), %r13     # advance to next tmp row
    dec     %rdi
    jnz     .row1

# ---------------- Part 2: D = beta * D + tmp * C ----------------
    mov     (%rsp), %rdi            # rdi = ni
    mov     %rbp, %r9               # r9 = C (walks whole matrices' rows)
.p2row:
    # scale current D row by beta
    mov     %r14, %rax
    mov     16(%rsp), %rcx          # rcx = nl
.bvec:
    cmp     $4, %rcx
    jl      .btail
    vmovupd (%rax), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rax)
    add     $32, %rax
    sub     $4, %rcx
    jmp     .bvec
.btail:
    test    %rcx, %rcx
    jz      .bdone
    vmulsd  (%rax), %xmm7, %xmm3
    vmovsd  %xmm3, (%rax)
    add     $8, %rax
    dec     %rcx
    jmp     .btail
.bdone:

    # k-loop over nj: Drow[j] += tmp[i][k] * C[k][j]
    mov     %r13, %rbx              # rbx = tmp row
    mov     %r15, %rdx              # rdx = nj
.ckloop:
    vbroadcastsd (%rbx), %ymm2     # ymm2 = tmp[i][k]
    add     $8, %rbx
    mov     %r14, %rax              # D row pointer
    mov     16(%rsp), %rcx          # rcx = nl
.cjvec:
    cmp     $4, %rcx
    jl      .cjtail
    vmovupd (%rax), %ymm3
    vmulpd  (%r9), %ymm3, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rax)
    add     $32, %rax
    add     $32, %r9
    sub     $4, %rcx
    jmp     .cjvec
.cjtail:
    test    %rcx, %rcx
    jz      .cjdone
    vmulsd  (%r9), %xmm2, %xmm3
    vaddsd  (%rax), %xmm3, %xmm3
    vmovsd  %xmm3, (%rax)
    add     $8, %rax
    add     $8, %r9
    dec     %rcx
    jmp     .cjtail
.cjdone:
    dec     %rdx
    jnz     .ckloop
    # %r9 has advanced by nj*nl doubles: at start of C rows for next i.

    lea     (%r13,%r15,8), %r13     # next tmp row
    mov     16(%rsp), %rax          # rax = nl
    shl     $3, %rax
    add     %rax, %r14              # next D row
    dec     %rdi
    jnz     .p2row

    add     $48, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   mm2, .-mm2
