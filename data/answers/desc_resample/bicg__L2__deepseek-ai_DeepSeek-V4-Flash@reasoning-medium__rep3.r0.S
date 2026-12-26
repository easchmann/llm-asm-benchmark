.text
.globl bicg
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# System V AMD64, uses AVX2 (YMM registers) and SSE2 scalar/SSE3.
bicg:
    # Save callee-saved registers and set up frame pointer
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load arguments into callee-saved / caller-saved registers
    movq 16(%rbp), %r11        # r  (7th argument)
    movq %rdi, %r12            # m
    movq %rsi, %r13            # n
    movq %rdx, %r14            # A
    movq %rcx, %r15            # s
    movq %r8, %rbx             # q
    movq %r9, %rbp             # p

    # Initialize s[0..m-1] to zero using AVX2
    leaq (%r15), %rcx          # s_ptr
    movq %r12, %rdx
    shrq $2, %rdx              # vector count = m/4
    vpxor %ymm0, %ymm0, %ymm0  # zero vector

.Lzero_vec_loop:
    testq %rdx, %rdx
    jz .Lzero_vec_done
    vmovupd %ymm0, (%rcx)
    addq $32, %rcx
    decq %rdx
    jmp .Lzero_vec_loop
.Lzero_vec_done:
    # handle scalar remainder (m % 4)
    movq %r12, %rdx
    andq $3, %rdx
.Lzero_scalar_loop:
    testq %rdx, %rdx
    jz .Lzero_done
    vmovsd %xmm0, (%rcx)
    addq $8, %rcx
    decq %rdx
    jmp .Lzero_scalar_loop
.Lzero_done:

    # Main loop over rows i = 0..n-1
    xorl %r8d, %r8d            # i = 0
.Lrow_loop:
    cmpq %r13, %r8
    jge .Lrow_done

    # row_ptr = A + i*m
    movq %r14, %rcx
    movq %r8, %rax
    imulq %r12, %rax           # i*m
    leaq (%rcx,%rax,8), %rcx   # row_ptr

    # Load r[i], broadcast
    movq %r11, %rax
    vmovsd (%rax,%r8,8), %xmm1
    vbroadcastsd %xmm1, %ymm1  # ymm1 = {r_i, r_i, r_i, r_i}

    # Initialize q accumulators
    vpxor %ymm2, %ymm2, %ymm2  # vector accumulator for q
    vxorpd %xmm6, %xmm6, %xmm6 # scalar accumulator for tail

    # Set up pointers for the row
    leaq (%rbp), %rdi          # p_ptr
    leaq (%r15), %rsi          # s_ptr

    # Vectorized portion (4 doubles at a time)
    movq %r12, %rdx
    shrq $2, %rdx              # vcount
    testq %rdx, %rdx
    jz .Ltail

.Lvec_loop:
    vmovupd (%rcx), %ymm3      # a_vec
    vmovupd (%rdi), %ymm4      # p_vec
    vmulpd %ymm3, %ymm4, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2 # q_acc += a*p

    vmovupd (%rsi), %ymm5      # s_vec
    vmulpd %ymm3, %ymm1, %ymm6 # a * r_i
    vaddpd %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%rsi)      # store updated s

    addq $32, %rcx
    addq $32, %rdi
    addq $32, %rsi
    decq %rdx
    jnz .Lvec_loop

.Ltail:
    # Scalar remainder (m % 4)
    movq %r12, %rdx
    andq $3, %rdx
    testq %rdx, %rdx
    jz .Lcombine

.Lscalar_loop:
    movsd (%rcx), %xmm3        # a
    movsd (%rdi), %xmm4        # p_j
    movapd %xmm3, %xmm5
    mulsd %xmm4, %xmm5         # a*p
    addsd %xmm5, %xmm6         # q_scalar += a*p

    movsd (%rsi), %xmm5        # s_j
    mulsd %xmm1, %xmm3         # a * r_i
    addsd %xmm3, %xmm5
    movsd %xmm5, (%rsi)

    addq $8, %rcx
    addq $8, %rdi
    addq $8, %rsi
    decq %rdx
    jnz .Lscalar_loop

.Lcombine:
    # Horizontal sum of q vector accumulator
    vextractf128 $1, %ymm2, %xmm0   # high lane
    vaddpd %xmm0, %xmm2, %xmm0      # low + high
    vhaddpd %xmm0, %xmm0, %xmm0     # horizontal add
    vaddsd %xmm6, %xmm0, %xmm0      # add scalar tail part
    leaq (%rbx), %rax
    vmovsd %xmm0, (%rax,%r8,8)      # q[i] = result

    incq %r8
    jmp .Lrow_loop

.Lrow_done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
