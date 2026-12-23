# void gesummv(long n, double alpha, double beta,
#               const double *A, const double *B,
#               double *tmp, const double *x, double *y)
#
# SysV argument mapping (per the problem statement's declared order):
#   n -> rdi, alpha -> xmm0, beta -> xmm1,
#   A -> rdx, B -> rcx, tmp -> r8, x -> r9, y -> first stack argument
#
# Computes, for each row i:
#   tmp[i] = sum_j A[i*n+j]*x[j]
#   y[i]   = alpha*tmp[i] + beta * sum_j B[i*n+j]*x[j]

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

    # Copy arguments out of volatile registers into callee-saved ones
    mov     %r9,  %r10              # r10 = x (constant for entire call); free r9
    mov     %rdx, %r12              # r12 = current row of A
    mov     %rcx, %r13              # r13 = current row of B
    mov     %r8,  %r15              # r15 = current element of tmp
    mov     16(%rbp), %r14          # r14 = current element of y (stack arg)
    mov     %rdi, %r9               # r9 = n (scalar-tail upper bound)

    # Derived values
    mov     %rdi, %rbx              # rbx = row byte stride = n*8
    shl     $3, %rbx
    mov     %rdi, %rsi              # rsi = n - (n mod 4), vector-loop limit
    and     $-4, %rsi
    mov     %rdi, %rdi              # rdi = row counter (n down to 1)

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
    vmulpd  %ymm6, %ymm4, %ymm4
    vmulpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm3, %ymm3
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

    # Step D: horizontal sums and final combine
.Lrow_done:
    # tmp[i] = horizontal sum of ymm2
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  %xmm2, (%r15)           # store tmp[i]

    # sum(B*x) = horizontal sum of ymm3
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    # y[i] = alpha*tmp[i] + beta*(sum B*x)
    vmulsd  %xmm0, %xmm2, %xmm4
    vmulsd  %xmm1, %xmm3, %xmm5
    vaddsd  %xmm4, %xmm4, %xmm4     # (kept as written below; see note)
    vmulsd  %xmm0, %xmm2, %xmm4     # alpha * tmp[i]
    vmulsd  %xmm1, %xmm3, %xmm5     # beta * sum(B*x)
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
