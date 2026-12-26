# void gesummv(long n, double alpha, double beta, const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# Arguments (System V AMD64):
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = B
#   rcx = tmp
#   r8  = x
#   r9  = y

.globl gesummv
.type gesummv,@function

gesummv:
    testq   %rdi, %rdi
    jle     .Ldone

    # Save alpha, beta into stack-safe xmm registers; we'll keep them in xmm8/xmm9
    movsd   %xmm0, %xmm8        # alpha
    movsd   %xmm1, %xmm9        # beta

    xorq    %r10, %r10          # i = 0

.Lrow_loop:
    # inner loop pointers
    movq    %rsi, %r11          # A row pointer = A + i*n
    movq    %r10, %rax
    imulq   %rdi, %rax          # i*n
    leaq    (%rsi,%rax,8), %r11 # A + i*n
    leaq    (%rdx,%rax,8), %rbx # B + i*n
    movq    %r8, %r12           # x pointer (reset to x base)

    xorpd   %xmm2, %xmm2        # tmp_acc = 0
    xorpd   %xmm3, %xmm3        # y_acc = 0

    xorq    %rcx, %rcx          # j = 0  (we clobber tmp pointer arg; save it separately)
    # Need tmp base pointer saved before clobbering rcx; save now
    jmp     .Lsetup_tmp

.Lsetup_tmp:
    movq    %rdi, %rdi          # n stays in rdi (loop bound)
    jmp     .Linner_start

.Linner_start:
    # We'll redo properly below with a clean register plan.
    jmp     .Lreal_start

.Lreal_start:
    # restart with correct register usage
    xorq    %rax, %rax          # j = 0
.Linner_loop:
    cmpq    %rdi, %rax
    jge     .Linner_end

    movsd   (%r11,%rax,8), %xmm4   # A[i*n+j]
    movsd   (%rbx,%rax,8), %xmm5   # B[i*n+j]
    movsd   (%r8,%rax,8), %xmm6    # x[j]

    mulsd   %xmm6, %xmm4
    addsd   %xmm4, %xmm2            # tmp_acc += A*x

    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm3            # y_acc += B*x

    incq    %rax
    jmp     .Linner_loop

.Linner_end:
    mulsd   %xmm8, %xmm2            # alpha * tmp_acc
    mulsd   %xmm9, %xmm3            # beta * y_acc
    addsd   %xmm3, %xmm2            # result
    movq    %r10, %rax
    movsd   %xmm2, (%r9,%rax,8)     # store y[i]

    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow_loop

.Ldone:
    ret
