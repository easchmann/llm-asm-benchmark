.section .text
.globl bicg
.type bicg, @function
bicg:
    # Load 7th argument (r) before modifying stack
    mov 8(%rsp), %r11          # r

    # Save callee-saved registers
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Save arguments in callee-saved registers
    mov %rdi, %r12             # m
    mov %rsi, %r13             # n
    mov %rdx, %r14             # A
    mov %rcx, %r15             # s
    mov %r8, %rbx              # q
    mov %r9, %rbp              # p

    # Zero s (output array) because its initial contents are undefined
    vxorpd %ymm0, %ymm0, %ymm0
    mov %r15, %rdi             # s_ptr
    mov %r12, %rsi
    shr $2, %rsi               # m_vec = m / 4
    mov %r12, %rcx
    and $3, %rcx               # rem = m % 4

    test %rsi, %rsi
    jz .Lzero_rem
.Lzero_vec:
    vmovupd %ymm0, (%rdi)
    add $32, %rdi
    dec %rsi
    jnz .Lzero_vec
.Lzero_rem:
    test %rcx, %rcx
    jz .Lzero_done
.Lzero_scalar:
    vmovsd %xmm0, (%rdi)
    add $8, %rdi
    dec %rcx
    jnz .Lzero_scalar
.Lzero_done:

    # Recompute loop constants
    mov %r12, %rsi
    shr $2, %rsi               # m_vec
    mov %r12, %rdi
    and $3, %rdi               # rem

    # Initialize row pointer and row index
    mov %r14, %rdx             # row_A_ptr = A
    xor %r10, %r10             # i = 0

.Louter:
    # Load r[i] and broadcast to YMM0
    vmovsd (%r11, %r10, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Zero accumulators
    vxorpd %ymm4, %ymm4, %ymm4     # vector dot product accumulator
    vxorpd %xmm5, %xmm5, %xmm5     # scalar dot product accumulator

    # Set up inner-loop pointers
    mov %rbp, %r8            # p_ptr
    mov %r15, %r9            # s_ptr
    mov %rsi, %rcx           # vector loop counter (m_vec)

    test %rcx, %rcx
    jz .Lremainder

.Lvector:
    vmovupd (%rdx), %ymm1            # load 4 elements of A
    vmovupd (%r8), %ymm2             # load 4 elements of p
    vmovupd (%r9), %ymm3             # load 4 elements of s

    vmulpd %ymm1, %ymm2, %ymm6       # ymm6 = A * p
    vaddpd %ymm6, %ymm4, %ymm4       # dot += ymm6

    vmulpd %ymm1, %ymm0, %ymm6       # ymm6 = A * r_i
    vaddpd %ymm6, %ymm3, %ymm3       # s += ymm6

    vmovupd %ymm3, (%r9)             # store updated s

    add $32, %rdx
    add $32, %r8
    add $32, %r9
    dec %rcx
    jnz .Lvector

.Lremainder:
    mov %rdi, %rcx           # remainder counter
    test %rcx, %rcx
    jz .Lhorizontal

.Lscalar:
    vmovsd (%rdx), %xmm1             # A_ij
    vmovsd (%r8), %xmm2              # p_j
    vmovsd (%r9), %xmm3              # s_j

    vmulsd %xmm1, %xmm2, %xmm4       # xmm4 = A_ij * p_j
    vaddsd %xmm4, %xmm5, %xmm5       # scalar dot accumulator

    vmulsd %xmm1, %xmm0, %xmm4       # xmm4 = A_ij * r_i
    vaddsd %xmm4, %xmm3, %xmm3       # s_j += A_ij * r_i

    vmovsd %xmm3, (%r9)              # store s_j

    add $8, %rdx
    add $8, %r8
    add $8, %r9
    dec %rcx
    jnz .Lscalar

.Lhorizontal:
    # Horizontal sum of ymm4 (4 doubles) into xmm4
    vextractf128 $1, %ymm4, %xmm6
    vaddpd %xmm6, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4      # xmm4[0] = sum of 4 lanes

    vaddsd %xmm4, %xmm5, %xmm5       # total dot product in xmm5

    # Store q[i]
    vmovsd %xmm5, (%rbx, %r10, 8)

    # Next row
    inc %r10
    cmp %r10, %r13
    jne .Louter

    # Restore callee-saved registers and return
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size bicg, .-bicg
