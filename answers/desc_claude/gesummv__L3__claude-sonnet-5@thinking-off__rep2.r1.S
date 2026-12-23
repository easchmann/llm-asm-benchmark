/* call-id: 298906 */
.text
.globl gesummv
.type gesummv,@function

# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
#
# Args (SysV):
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = B
#   rcx = tmp
#   r8  = x
#   r9  = y

gesummv:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    subq    $32, %rsp
    movsd   %xmm0, 0(%rsp)      # alpha
    movsd   %xmm1, 8(%rsp)      # beta

    movq    %rdi, %r10          # n
    movq    %rsi, %r11          # A
    movq    %rdx, %r12          # B
    movq    %rcx, %r13          # tmp
    movq    %r8,  %r14          # x
    movq    %r9,  %r15          # y

    xorq    %rbx, %rbx          # i = 0

.Lrow_loop:
    cmpq    %r10, %rbx
    jge     .Lend_rows

    # compute row offset: i*n
    movq    %rbx, %rax
    imulq   %r10, %rax          # rax = i*n

    leaq    (%r11,%rax,8), %r8  # A + i*n  (pointer to row i of A)
    leaq    (%r12,%rax,8), %r9  # B + i*n  (pointer to row i of B)

    # vector accumulators for dot products
    vxorpd  %ymm2, %ymm2, %ymm2   # acc for A row . x
    vxorpd  %ymm3, %ymm3, %ymm3   # acc for B row . x

    xorq    %rcx, %rcx            # j = 0
    movq    %r10, %rsi            # n
    movq    %rsi, %rdx
    andq    $-4, %rdx             # n rounded down to multiple of 4

.Lcol_vec:
    cmpq    %rdx, %rcx
    jge     .Lcol_tail_setup

    vmovupd (%r8,%rcx,8), %ymm4      # A row chunk
    vmovupd (%r9,%rcx,8), %ymm5      # B row chunk
    vmovupd (%r14,%rcx,8), %ymm6     # x chunk

    vfmadd231pd %ymm6, %ymm4, %ymm2   # acc_A += A*x
    vfmadd231pd %ymm6, %ymm5, %ymm3   # acc_B += B*x

    addq    $4, %rcx
    jmp     .Lcol_vec

.Lcol_tail_setup:
    # horizontal sum of ymm2 and ymm3 into scalars
    vextractf128 $1, %ymm2, %xmm7
    vextractf128 $1, %ymm3, %xmm8
    vaddpd  %xmm7, %xmm2, %xmm2
    vaddpd  %xmm8, %xmm3, %xmm3
    vhaddpd %xmm2, %xmm2, %xmm2
    vhaddpd %xmm3, %xmm3, %xmm3
    # xmm2[0] = sumA (partial), xmm3[0] = sumB (partial)

.Lcol_tail:
    cmpq    %rsi, %rcx
    jge     .Lrow_done

    movsd   (%r8,%rcx,8), %xmm4
    movsd   (%r9,%rcx,8), %xmm5
    movsd   (%r14,%rcx,8), %xmm6

    mulsd   %xmm6, %xmm4
    mulsd   %xmm6, %xmm5

    addsd   %xmm4, %xmm2
    addsd   %xmm5, %xmm3

    incq    %rcx
    jmp     .Lcol_tail

.Lrow_done:
    # tmp[i] = sumA (store, not strictly needed but allowed as scratch)
    movsd   %xmm2, (%r13,%rbx,8)

    # y[i] = alpha*sumA + beta*sumB
    movsd   0(%rsp), %xmm0       # alpha
    movsd   8(%rsp), %xmm1       # beta
    mulsd   %xmm2, %xmm0         # alpha*sumA
    mulsd   %xmm3, %xmm1         # beta*sumB
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r15,%rbx,8)

    incq    %rbx
    jmp     .Lrow_loop

.Lend_rows:
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
.Ldone:
    vzeroupper
    ret

.size gesummv, .-gesummv
