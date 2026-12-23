# void gesummv(long n, double alpha, double beta,
#               const double *A, const double *B,
#               double *tmp, const double *x, double *y)
#
# System V AMD64 mapping (integer-class args in declared order):
#   n -> rdi, A -> rsi, B -> rdx, tmp -> rcx, x -> r8, y -> r9
#   alpha -> xmm0, beta -> xmm1
#
# Computes, for each row i:
#   tmp[i] = sum_j A[i*n+j]*x[j]
#   y[i]   = alpha*tmp[i] + beta*sum_j B[i*n+j]*x[j]

    .text
    .globl  gesummv
    .type   gesummv, @function
    .p2align 4
gesummv:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Stash arguments in callee-saved registers
    mov     %rsi, %r12              # r12 = current row of A
    mov     %rdx, %r13              # r13 = current row of B
    mov     %rcx, %r15              # r15 = current element of tmp
    mov     %r8,  %r10              # r10 = x (constant for the whole call)
    mov     %r9,  %r14              # r14 = current element of y
    mov     %rdi, %r9               # r9  = n (scalar-tail upper bound)

    # Derived values
    mov     %rdi, %rbx              # rbx = row byte stride = n*8
    shl     $3, %rbx
    mov     %rdi, %rsi              # rsi = n - (n mod 4), vector-loop limit
    and     $-4, %rsi               # rdi = row counter (n down to 1)

    .p2align 4
.Lrow_loop:
    # Step A: zero accumulators, reset column index
    vxorpd  %ymm2, %ymm2, %ymm2     # vector accumulator for tmp[i]
    vxorpd  %ymm3, %ymm3, %ymm3     # vector accumulator for sum(B*x)
    xor     %rcx, %rcx              # j = 0

    # Step B: vectorized inner loop, j in steps of 4 while j < n-(n%4)
    .p2align 4
.Lvec_loop:
    cmp     %rsi, %rcx
    jae     .Ltail_loop
    vmovupd (%r12,%rcx,8), %ymm4    # A[i][j..j+3]
    vmovupd (%r13,%rcx,8), %ymm5    # B[i][j..j+3]
    vmovupd (%r10,%rcx,8), %ymm6    # x[j..j+3]
    vmulpd  %ymm6, %ymm4, %ymm4     # A*x
    vmulpd  %ymm6, %ymm5, %ymm5     # B*x
    vaddpd  %ymm4, %ymm2, %ymm2     # accumulate tmp[i] partials
    vaddpd  %ymm5, %ymm3, %ymm3     # accumulate y[i] partials
    add     $4, %rcx
    jmp     .Lvec_loop

    # Step C: scalar tail for the last n mod 4 elements
    .p2align 4
.Ltail_loop:
    cmp     %r9, %rcx
    jae     .Lrow_done
    vmovsd  (%r12,%rcx,8), %xmm7    # A[i][j]
    vmovsd  (%r13,%rcx,8), %xmm8    # B[i][j]
    vmovsd  (%r10,%rcx,8), %xmm9    # x[j]
    vmulsd  %xmm9, %xmm7, %xmm7
    vmulsd  %xmm9, %xmm8, %xmm8
    vaddsd  %xmm7, %xmm2, %xmm2     # accumulate into low lane
    vaddsd  %xmm8, %xmm3, %xmm3
    inc     %rcx
    jmp     .Ltail_loop

    # Step D: horizontal sum of ymm2 -> scalar; store tmp[i]
    .p2align 4
.Lrow_done:
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2     # xmm2 = sum_j A[i][j]*x[j]
    vmovsd  %xmm2, (%r15)           # tmp[i]

    # Horizontal sum of ymm3 -> scalar sum(B*x)
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3     # xmm3 = sum_j B[i][j]*x[j]

    # y[i] = alpha*tmp[i] + beta*sum(B*x)
    vmulsd  %xmm2, %xmm0, %xmm4     # alpha * tmp[i]
    vmulsd  %xmm3, %xmm1, %xmm5     # beta * sum(B*x)
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14)

    # Step E: advance pointers, next row
    add     %rbx, %r12
    add     %rbx, %r13
    add     $8, %r14
    add     $8, %r15
    dec     %rdi
    jnz     .Lrow_loop

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   gesummv, .-gesummv
