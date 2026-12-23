    .text
    .globl trmv
    .type trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y

trmv:
    # Save callee-saved registers we will use
    pushq %rbp
    movq  %rsp, %rbp

    movq %rdi, %r8      # r8 = n
    movq %rsi, %r9      # r9 = L
    movq %rdx, %r10     # r10 = x
    movq %rcx, %r11     # r11 = y

    xorl %eax, %eax     # i = 0 (use eax for lower 32 bits)

.Lrow_loop:
    cmpq %r8, %rax
    jge .Ldone

    xorl %ebx, %ebx     # j = 0 (use ebx)
    vxorpd %ymm0, %ymm0, %ymm0   # accumulator = 0

.Lcol_loop:
    cmpq %rax, %rbx
    jg .Lnext_row

    # compute offset i*n + j
    # rcx is used for temp here
    movq %rax, %rcx
    imulq %r8, %rcx
    addq %rbx, %rcx

    # L[i*n + j]
    vmovsd (%r9,%rcx,8), %xmm1

    # x[j]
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
    xorl %eax, %eax
    popq %rbp
    ret
    .size trmv, .-trmv
