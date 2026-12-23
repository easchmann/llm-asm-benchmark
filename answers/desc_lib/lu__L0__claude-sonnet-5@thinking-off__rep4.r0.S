# long lu(long n, double *A, long *ipiv)
#
# rdi = n, rsi = A, rdx = ipiv
#
# Registers used throughout:
#   r12 = n
#   r13 = A
#   r14 = ipiv
#   r15 = info
#   rbx = k
#
.text
.globl lu
.type lu,@function
lu:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    mov %rdi, %r12      # n
    mov %rsi, %r13      # A
    mov %rdx, %r14      # ipiv
    xor %r15, %r15      # info = 0

    xor %rbx, %rbx      # k = 0
.k_loop:
    cmp %r12, %rbx
    jge .done

    # find pivot p: scan i = k+1 .. n-1, compare fabs(A[i*n+k]) vs fabs(A[p*n+k])
    mov %rbx, %rbp       # p = k
    # load current max abs value: A[p*n+k]
    mov %rbp, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13,%rax,8), %xmm0
    andpd .absmask(%rip), %xmm0   # xmm0 = fabs(A[p*n+k])  (current best)

    mov %rbx, %rcx
    inc %rcx             # i = k+1
.pivot_loop:
    cmp %r12, %rcx
    jge .pivot_done
    mov %rcx, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13,%rax,8), %xmm1
    andpd .absmask(%rip), %xmm1
    ucomisd %xmm0, %xmm1
    jbe .pivot_no_update
    movsd %xmm1, %xmm0
    mov %rcx, %rbp
.pivot_no_update:
    inc %rcx
    jmp .pivot_loop
.pivot_done:

    # ipiv[k] = p
    mov %rbp, (%r14,%rbx,8)

    # check A[p*n+k] != 0.0
    mov %rbp, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13,%rax,8), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jne .pivot_nonzero
    # A[p*n+k] == 0.0
    test %r15, %r15
    jnz .after_zero_check
    lea 1(%rbx), %r15
    jmp .after_zero_check

.pivot_nonzero:
    cmp %rbp, %rbx
    je .no_swap
    # swap rows k and p: for j=0..n-1 swap A[k*n+j], A[p*n+j]
    mov %rbx, %rax
    imul %r12, %rax
    lea (%r13,%rax,8), %r8      # r8 = &A[k*n]
    mov %rbp, %rax
    imul %r12, %rax
    lea (%r13,%rax,8), %r9      # r9 = &A[p*n]

    xor %rcx, %rcx               # j = 0
    mov %r12, %r10
    # vectorized swap by 4 doubles using AVX
.swap_vec:
    lea -3(%r10), %r11
    cmp %r11, %rcx
    jge .swap_scalar
    vmovupd (%r8,%rcx,8), %ymm0
    vmovupd (%r9,%rcx,8), %ymm1
    vmovupd %ymm1, (%r8,%rcx,8)
    vmovupd %ymm0, (%r9,%rcx,8)
    add $4, %rcx
    jmp .swap_vec
.swap_scalar:
    cmp %r10, %rcx
    jge .swap_done
    movsd (%r8,%rcx,8), %xmm0
    movsd (%r9,%rcx,8), %xmm1
    movsd %xmm1, (%r8,%rcx,8)
    movsd %xmm0, (%r9,%rcx,8)
    inc %rcx
    jmp .swap_scalar
.swap_done:
.no_swap:

    # for i = k+1 .. n-1: A[i*n+k] /= A[k*n+k]
    mov %rbx, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13,%rax,8), %xmm0   # xmm0 = A[k*n+k]

    mov %rbx, %rcx
    inc %rcx
.div_loop:
    cmp %r12, %rcx
    jge .div_done
    mov %rcx, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13,%rax,8), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, (%r13,%rax,8)
    inc %rcx
    jmp .div_loop
.div_done:

.after_zero_check:
    # update trailing submatrix:
    # for i = k+1 .. n-1:
    #   mik = A[i*n+k]
    #   for j = k+1 .. n-1: A[i*n+j] -= mik * A[k*n+j]
    lea 1(%rbx), %r8          # i = k+1 (loop var)
    # pointer to row k start (for A[k*n+j])
    mov %rbx, %rax
    imul %r12, %rax
    lea (%r13,%rax,8), %r9    # r9 = &A[k*n]

.update_i_loop:
    cmp %r12, %r8
    jge .update_i_done

    mov %r8, %rax
    imul %r12, %rax
    lea (%r13,%rax,8), %r10   # r10 = &A[i*n]

    movsd (%r10,%rbx,8), %xmm0   # mik = A[i*n+k]
    # broadcast mik into ymm for vector mult
    vmovddup %xmm0, %xmm2
    vinsertf128 $1, %xmm2, %ymm2, %ymm2   # ymm2 = mik broadcast (4x)

    lea 1(%rbx), %rcx          # j = k+1
    mov %r12, %r11
.update_j_vec:
    lea -3(%r11), %rax
    cmp %rax, %rcx
    jge .update_j_scalar
    vmovupd (%r9,%rcx,8), %ymm3     # A[k*n+j..j+3]
    vmovupd (%r10,%rcx,8), %ymm4    # A[i*n+j..j+3]
    vmulpd %ymm2, %ymm3, %ymm5
    vsubpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r10,%rcx,8)
    add $4, %rcx
    jmp .update_j_vec
.update_j_scalar:
    cmp %r12, %rcx
    jge .update_j_done
    movsd (%r9,%rcx,8), %xmm3
    movsd (%r10,%rcx,8), %xmm4
    mulsd %xmm0, %xmm3
    subsd %xmm3, %xmm4
    movsd %xmm4, (%r10,%rcx,8)
    inc %rcx
    jmp .update_j_scalar
.update_j_done:

    inc %r8
    jmp .update_i_loop
.update_i_done:

    inc %rbx
    jmp .k_loop

.done:
    mov %r15, %rax
    vzeroupper
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.section .rodata
.align 16
.absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
