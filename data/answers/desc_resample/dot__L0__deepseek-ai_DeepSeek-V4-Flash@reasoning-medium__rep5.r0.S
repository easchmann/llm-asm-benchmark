# dot product implementation using AVX
# long n in rdi, const double *x in rsi, const double *y in rdx
# returns double in xmm0

.text
.globl dot
.type dot, @function
dot:
    # zero accumulator
    vxorpd %ymm0, %ymm0, %ymm0
    xorl %ecx, %ecx                 # i = 0

    # if n < 4, go directly to scalar tail
    cmpq $4, %rdi
    jl  .Lscalar_tail

    # vector loop: process 4 doubles at a time
    leaq -4(%rdi), %r8              # limit = n - 4
.Lloop:
    vmovupd (%rsi,%rcx,8), %ymm1    # x[i..i+3]
    vmovupd (%rdx,%rcx,8), %ymm2    # y[i..i+3]
    vmulpd %ymm2, %ymm1, %ymm3      # product
    vaddpd %ymm3, %ymm0, %ymm0      # accumulate
    addq $4, %rcx
    cmpq %r8, %rcx
    jle .Lloop

    # reduce the 4-lane accumulator to a single double
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Lscalar_tail:
    # handle remaining elements one by one
    cmpq %rdi, %rcx
    jge .Ldone
    vmovsd (%rsi,%rcx,8), %xmm1
    vmovsd (%rdx,%rcx,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rcx
    jmp .Lscalar_tail

.Ldone:
    vzeroupper
    ret
.size dot, .-dot

.section .note.GNU-stack,"",@progbits
