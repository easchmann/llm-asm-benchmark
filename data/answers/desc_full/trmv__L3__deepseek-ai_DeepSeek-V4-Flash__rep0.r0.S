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
    jg .Lnext_row

    # use AVX for 4 doubles at a time, but handle boundary
    movq %rcx, %r9
    movq %rbx, %r10
    subq %rcx, %r10            # count = i - j + 1  (number of elems to process in row)
    incq %r10

    # process in chunks of 4
.Lchunk4:
    cmpq $4, %r10
    jl .Lscalar

    vmovupd (%r8,%rcx,8), %ymm1       # load L[i][j..j+3]
    vmovupd (%r13,%rcx,8), %ymm2      # load x[j..j+3]
    vmulpd %ymm2, %ymm1, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    addq $4, %rcx
    subq $4, %r10
    jmp .Lchunk4

.Lscalar:
    testq %r10, %r10
    jz .Lstore_acc

    # scalar remainder
.Lscalar_loop:
    movsd (%r8,%rcx,8), %xmm1
    movsd (%r13,%rcx,8), %xmm2
    mulsd %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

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
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size trmv, .-trmv
