    .text
    .globl trmv
    .type trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y

trmv:
    pushq %rbx           # save callee-saved register

    movq %rdi, %r8       # r8 = n
    movq %rsi, %r9       # r9 = L
    movq %rdx, %r10      # r10 = x
    movq %rcx, %r11      # r11 = y

    xorl %eax, %eax      # i = 0

.Lrow_loop:
    cmpq %r8, %rax
    jge .Ldone

    xorl %ebx, %ebx      # j = 0
    vxorpd %ymm0, %ymm0, %ymm0   # accumulator = 0.0

.Lcol_loop:
    cmpq %rax, %rbx
    jg .Lnext_row

    # offset = i*n + j
    movq %rax, %rdx
    imulq %r8, %rdx
    addq %rbx, %rdx

    # load L[i*n+j] and x[j]
    vmovsd (%r9,%rdx,8), %xmm1
    vmovsd (%r10,%rbx,8), %xmm2

    # accumulate
    vmulsd %xmm1, %xmm2, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0

    incq %rbx
    jmp .Lcol_loop

.Lnext_row:
    vmovsd %xmm0, (%r11,%rax,8)   # y[i] = sum
    incq %rax
    jmp .Lrow_loop

.Ldone:
    popq %rbx            # restore callee-saved register
    xorl %eax, %eax
    ret
    .size trmv, .-trmv
