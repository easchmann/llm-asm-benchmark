.section .text
.globl bicg
.type bicg, @function
# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# A is n x m row-major. s and p have m elements, q and r have n elements.
# s and q are outputs. No aliasing. m,n >= 1.
bicg:
    .cfi_startproc
    # Save callee-saved registers
    pushq %rbx
    .cfi_offset %rbx, -8
    pushq %rbp
    .cfi_offset %rbp, -16
    pushq %r12
    .cfi_offset %r12, -24
    pushq %r13
    .cfi_offset %r13, -32
    pushq %r14
    .cfi_offset %r14, -40
    pushq %r15
    .cfi_offset %r15, -48
    .cfi_def_cfa_offset 48

    # Arguments: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, [rsp+56]=r
    movq %rdi, %rbx          # m
    movq %rsi, %rbp          # n
    movq %rdx, %r12          # A
    movq %rcx, %r13          # s
    movq %r9, %r14           # p
    movq %r8, %r15           # q
    movq 56(%rsp), %r10      # r

    # Zero s array (m elements)
    vxorpd %ymm0, %ymm0, %ymm0
    xorq %rax, %rax
    movq %rbx, %rcx
    shrq $2, %rcx            # rcx = m/4
    testq %rcx, %rcx
    jz .Lzero_scalar
.Lzero_vec:
    vmovupd %ymm0, (%r13,%rax,8)
    addq $4, %rax
    decq %rcx
    jnz .Lzero_vec
.Lzero_scalar:
    movq %rbx, %rcx
    andq $3, %rcx            # rcx = m%4
    testq %rcx, %rcx
    jz .Lzero_done
.Lzero_scalar_loop:
    vmovq %xmm0, (%r13,%rax,8)
    addq $1, %rax
    decq %rcx
    jnz .Lzero_scalar_loop
.Lzero_done:

    # Outer loop over rows i = 0..n-1
    movq %r12, %rdx          # rowA = A
    xorq %rsi, %rsi          # i = 0
.Louter_loop:
    # Load r[i] and broadcast to ymm1
    vmovsd (%r10,%rsi,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Dot product accumulators
    vxorpd %ymm2, %ymm2, %ymm2   # vector part (4 doubles)
    vxorpd %xmm6, %xmm6, %xmm6   # scalar part

    # Inner loop over columns j (vectorized, 4 doubles per iteration)
    movq %rbx, %rcx
    shrq $2, %rcx
    xorq %rax, %rax
    testq %rcx, %rcx
    jz .Linner_scalar

.Linner_vec_loop:
    # Load A[i][j:j+3] and p[j:j+3]
    vmovupd (%rdx,%rax,8), %ymm3
    vmovupd (%r14,%rax,8), %ymm4
    # ymm2 += ymm3 * ymm4
    vmulpd %ymm3, %ymm4, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    # s[j:j+3] += r_i * A[i][j:j+3]
    vmovupd (%r13,%rax,8), %ymm8
    vmulpd %ymm1, %ymm3, %ymm7
    vaddpd %ymm7, %ymm8, %ymm8
    vmovupd %ymm8, (%r13,%rax,8)

    addq $4, %rax
    decq %rcx
    jnz .Linner_vec_loop

.Linner_scalar:
    movq %rbx, %rcx
    andq $3, %rcx            # remainder elements
    testq %rcx, %rcx
    jz .Linner_done

.Linner_scalar_loop:
    vmovsd (%rdx,%rax,8), %xmm3
    vmovsd (%r14,%rax,8), %xmm4
    vmulsd %xmm3, %xmm4, %xmm7
    vaddsd %xmm7, %xmm6, %xmm6

    vmovsd (%r13,%rax,8), %xmm5
    vmulsd %xmm1, %xmm3, %xmm7
    vaddsd %xmm7, %xmm5, %xmm5
    vmovsd %xmm5, (%r13,%rax,8)

    addq $1, %rax
    decq %rcx
    jnz .Linner_scalar_loop

.Linner_done:
    # Horizontal sum of ymm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    # Add scalar remainder
    vaddsd %xmm6, %xmm2, %xmm2
    # Store q[i]
    vmovsd %xmm2, (%r15,%rsi,8)

    # Advance to next row
    leaq (%rdx,%rbx,8), %rdx   # rowA += m*8
    incq %rsi
    cmpq %rbp, %rsi
    jl .Louter_loop

    # Restore registers and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    .cfi_endproc
    ret
.size bicg, .-bicg
