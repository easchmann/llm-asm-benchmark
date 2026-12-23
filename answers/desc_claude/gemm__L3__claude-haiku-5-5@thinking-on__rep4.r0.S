# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# Computes C = beta*C + alpha*(A*B) in place.
#   rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
#   rcx = C, r8 = A, r9 = B
#
# Register use after setup:
#   r12 = ni, r13 = nj, r14 = nk, r15 = C, rbx = A, rbp = B

    .text
    .globl gemm
    .type  gemm, @function

gemm:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %r12            # ni
    mov  %rsi, %r13            # nj
    mov  %rdx, %r14            # nk
    mov  %rcx, %r15            # C
    mov  %r8,  %rbx            # A
    mov  %r9,  %rbp            # B

    unpcklpd %xmm0, %xmm0      # xmm0 = [alpha, alpha]
    unpcklpd %xmm1, %xmm1      # xmm1 = [beta,  beta]

    # ---- Step 1: C *= beta over all ni*nj elements ----
    mov  %r12, %rcx
    imul %r13, %rcx            # rcx = total = ni*nj
    mov  %rcx, %rdx
    and  $-2, %rdx             # rdx = even part of total
    xor  %rax, %rax
.Lscale_loop:
    cmp  %rdx, %rax
    jge  .Lscale_tail
    movupd (%r15,%rax,8), %xmm2
    mulpd  %xmm1, %xmm2
    movupd %xmm2, (%r15,%rax,8)
    add  $2, %rax
    jmp  .Lscale_loop
.Lscale_tail:
    cmp  %rcx, %rax
    jge  .Lscale_done
    movsd (%r15,%rax,8), %xmm2
    mulsd  %xmm1, %xmm2
    movsd %xmm2, (%r15,%rax,8)
    inc  %rax
    jmp  .Lscale_tail
.Lscale_done:

    # ---- Step 2: C += alpha * A * B  (i-k-j order) ----
    xor  %rdi, %rdi            # i = 0
.Li_loop:
    cmp  %r12, %rdi
    jge  .Ldone

    # r11 = &C[i][0]
    mov  %rdi, %r11
    imul %r13, %r11
    lea  (%r15,%r11,8), %r11

    # rcx = &A[i][0]
    mov  %rdi, %rcx
    imul %r14, %rcx
    lea  (%rbx,%rcx,8), %rcx

    xor  %rsi, %rsi            # k = 0
.Lk_loop:
    cmp  %r14, %rsi
    jge  .Lk_done

    # xmm2 = [alpha*A[i][k], alpha*A[i][k]]
    movsd (%rcx,%rsi,8), %xmm2
    mulsd %xmm0, %xmm2
    unpcklpd %xmm2, %xmm2

    # rax = &B[k][0]
    mov  %rsi, %rax
    imul %r13, %rax
    lea  (%rbp,%rax,8), %rax

    xor  %r10, %r10            # j = 0
    mov  %r13, %r8
    and  $-2, %r8              # r8 = even part of nj

.Lj_loop:
    cmp  %r8, %r10
    jge  .Lj_tail
    movupd (%rax,%r10,8), %xmm3
    mulpd  %xmm2, %xmm3
    movupd (%r11,%r10,8), %xmm4
    addpd  %xmm3, %xmm4
    movupd %xmm4, (%r11,%r10,8)
    add  $2, %r10
    jmp  .Lj_loop

.Lj_tail:
    cmp  %r13, %r10
    jge  .Lj_done
    movsd (%rax,%r10,8), %xmm3
    mulsd  %xmm2, %xmm3
    movsd (%r11,%r10,8), %xmm4
    addsd  %xmm3, %xmm4
    movsd %xmm4, (%r11,%r10,8)
    inc  %r10
    jmp  .Lj_tail

.Lj_done:
    inc  %rsi
    jmp  .Lk_loop

.Lk_done:
    inc  %rdi
    jmp  .Li_loop

.Ldone:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .size gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
