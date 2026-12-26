.section .rodata
.align 64
.Lmask1: .quad 0xFFFFFFFFFFFFFFFF, 0x0000000000000000
.Lmask2: .quad 0xFFFFFFFFFFFFFFFF, 0xFFFFFFFFFFFFFFFF
.Lmask3: .quad 0x0000000000000000, 0xFFFFFFFFFFFFFFFF

.text
.globl syrk
.type syrk, @function
syrk:
    # RDI = n, RSI = m, XMM0 = alpha, XMM1 = beta, RDX = C, RCX = A
    # Shadow registers for XMM0/XMM1
    vmovsd %xmm0, -8(%rsp)
    vmovsd %xmm1, -16(%rsp)

    # Check if m == 0
    test %rsi, %rsi
    je .Lexit_function

    # Load alpha, beta into YMM registers
    vbroadcastsd -8(%rsp), %ymm0      # ymm0 = alpha
    vbroadcastsd -16(%rsp), %ymm1     # ymm1 = beta

    # Compute n_aligned4 = n & ~3, m_aligned4 = m & ~3
    mov %rdi, %rax
    andq $-4, %rax
    mov %rax, %r12        # r12 = n_aligned4
    mov %rsi, %rax
    andq $-4, %rax
    mov %rax, %r13        # r13 = m_aligned4

    # Base pointers
    mov %rdx, %r14        # r14 = C base
    mov %rcx, %r15        # r15 = A base

    # Precompute row strides
    lea (%rdi, %rdi, 8), %r8    # r8 = n*8 (stride C row)
    lea (%rsi, %rsi, 8), %r9    # r9 = m*8 (stride A row)

    # Outer loop: i = 0..n-1
    xor %rax, %rax        # rax = i
.Louter_i:
    # Pointer to row i of A
    mov %r15, %r10
    imul %rax, %r9
    add %r9, %r10         # r10 = A + i*m

    # Inner loop: j = 0..i
    xor %rbx, %rbx        # rbx = j
.Linner_j:
    # Pointer to row j of A
    mov %r15, %r11
    imul %rbx, %r9
    add %r9, %r11         # r11 = A + j*m

    # Load C[i][j]
    vmovsd (%r14,%rax,8), %xmm2
    vfmadd213sd %xmm1, %xmm2, %xmm2   # xmm2 = beta * C[i][j]

    # Pointer to C[i][j] for store
    lea (%r14,%rax,8), %rcx
    add %rbx, %rcx        # rcx = &C[i][j]

    # k vectorized loop
    xor %rdx, %rdx        # rdx = k
    test %r13, %r13
    jz .Lscalar_k_loop

.Lvector_k:
    # Load 4 elements from A[i+k..k+3]
    vmovupd (%r10,%rdx,8), %ymm3
    vmovupd (%r11,%rdx,8), %ymm4

    # Dot product using FMA
    vfmadd231pd %ymm0, %ymm4, %ymm3   # ymm3 = alpha * A[i][k] * A[j][k] + ymm3
    vaddpd %ymm3, %ymm5, %ymm5        # ymm5 accumulates (init to zero before loop)

    addq $4, %rdx
    cmp %r13, %rdx
    jne .Lvector_k

    # Horizontal sum of ymm5
    vextractf128 $1, %ymm5, %xmm6
    vaddpd %xmm5, %xmm6, %xmm6
    vhaddpd %xmm6, %xmm6, %xmm6
    vperm2f128 $1, %ymm5, %ymm5, %ymm7
    vextractf128 $1, %ymm7, %xmm7
    vaddpd %xmm7, %xmm6, %xmm6
    vhaddpd %xmm6, %xmm6, %xmm6
    vaddsd %xmm6, %xmm2, %xmm2

    vxorpd %ymm5, %ymm5, %ymm5        # clear accumulator

.Lscalar_k_loop:
    # Remainder loop for k
    cmp %rsi, %rdx
    jae .Lstore_result
    vmovsd (%r10,%rdx,8), %xmm3
    vmovsd (%r11,%rdx,8), %xmm4
    vmulsd %xmm0, %xmm3, %xmm3
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    inc %rdx
    jmp .Lscalar_k_loop

.Lstore_result:
    vmovsd %xmm2, (%rcx)

    inc %rbx
    cmp %rax, %rbx
    jbe .Linner_j

    inc %rax
    cmp %rdi, %rax
    jne .Louter_i

.Lexit_function:
    vzeroupper
    ret

.size syrk, .-syrk
