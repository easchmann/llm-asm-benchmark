    .text
    .globl trmv
    .type trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
trmv:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp            # keep stack aligned

    movq %rdi, %r15          # n
    movq %rsi, %r12          # L
    movq %rdx, %r13          # x
    movq %rcx, %r14          # y

    xorl %ebx, %ebx          # i = 0
.Lrow_loop:
    cmpq %r15, %rbx
    jge .Ldone

    vxorpd %ymm0, %ymm0, %ymm0   # y[i] accumulator = 0.0

    # pointer to L[i][0] = L + i*n
    movq %r15, %rax
    imulq %rbx, %rax           # i*n
    leaq (%r12,%rax,8), %r8    # row_ptr = L + i*n*8 (bytes)

    xorl %ecx, %ecx            # j = 0

.Lcol_loop:
    cmpq %rbx, %rcx            # j <= i ?
    jg .Lstore_acc

    # compute count = i - j + 1
    movq %rbx, %r10
    subq %rcx, %r10
    incq %r10                  # count = i-j+1

    # Process in chunks of 4
    movq %r10, %r11
    shrq $2, %r11              # number of 4-element chunks
    testq %r11, %r11
    jz .Lscalar

.Lchunk4:
    vmovupd (%r8,%rcx,8), %ymm1       # load L[i][j..j+3]
    vmovupd (%r13,%rcx,8), %ymm2      # load x[j..j+3]
    vmulpd %ymm2, %ymm1, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    addq $4, %rcx
    subq $4, %r10
    decq %r11
    jnz .Lchunk4

.Lscalar:
    testq %r10, %r10
    jz .Lstore_acc

    # scalar remainder
.Lscalar_loop:
    vmovsd (%r8,%rcx,8), %xmm1
    vmovsd (%r13,%rcx,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0

    incq %rcx
    decq %r10
    jnz .Lscalar_loop

.Lstore_acc:
    # store y[i] (use low 64 bits of ymm0)
    vmovsd %xmm0, (%r14,%rbx,8)

.Lnext_row:
    incq %rbx
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size trmv, .-trmv
