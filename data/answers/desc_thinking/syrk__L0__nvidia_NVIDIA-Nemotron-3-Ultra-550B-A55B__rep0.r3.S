.section .text
.globl syrk
.type syrk, @function
syrk:
    # Prologue: save callee-saved registers
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments per System V AMD64 ABI:
    # rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
    movq    %rdi, %r10            # r10 = n
    movq    %rsi, %r11            # r11 = m
    movq    %rdx, %r12            # r12 = C (base pointer)
    movq    %rcx, %r13            # r13 = A (base pointer)

    # Broadcast alpha and beta to two lanes of XMM registers
    vmovddup %xmm0, %xmm2         # xmm2 = [alpha, alpha]
    vmovddup %xmm1, %xmm3         # xmm3 = [beta, beta]

    # Precompute stride_A = m * 8
    leaq    (,%r11,8), %r14       # r14 = stride_A = m * 8

    # Initialize loop counters
    xorq    %rax, %rax            # i = 0
    xorq    %rdi, %rdi            # i_n = i * n = 0
    xorq    %rsi, %rsi            # i_m = i * m = 0

.Louter_i:
    cmpq    %r10, %rax
    jge     .Lend_outer_i

    # Scale lower triangle row i by beta
    leaq    (%r12,%rdi,8), %rdx   # rdx = C_row_ptr = C + i*n*8
    movq    %rax, %rcx
    incq    %rcx
    shrq    $1, %rcx              # rcx = (i+1)/2 (number of vector pairs)
    testq   %rcx, %rcx
    jz      .Lscale_remainder

.Lscale_vec:
    vmovupd (%rdx), %xmm4
    vmulpd  %xmm3, %xmm4, %xmm4
    vmovupd %xmm4, (%rdx)
    addq    $16, %rdx
    decq    %rcx
    jnz     .Lscale_vec

.Lscale_remainder:
    testq   $1, %rax              # if i is even, there is a remainder element at j=i
    jnz     .Lafter_scale
    vmovsd  (%rdx), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx)

.Lafter_scale:
    # Inner loop over k
    xorq    %r15, %r15            # k = 0

.Lk_loop:
    cmpq    %r11, %r15
    jge     .Lend_k_loop

    # Load a_ik = A[i*m + k]
    leaq    (%r13,%rsi,8), %rdx   # rdx = A_i_row_ptr = A + i*m*8
    vmovsd  (%rdx,%r15,8), %xmm4  # load a_ik
    vunpcklpd %xmm4, %xmm4, %xmm4 # duplicate to both lanes
    vmulpd  %xmm2, %xmm4, %xmm4   # xmm4 = alpha * a_ik (two copies)

    # A_col_base = A + k*8
    leaq    (%r13,%r15,8), %r8    # r8 = j_ptr_A (starts at A[0,k])
    leaq    (%r12,%rdi,8), %r9    # r9 = C_ptr (starts at C_row_ptr)

    # Vector loop over j (same count as scaling)
    movq    %rax, %rcx
    incq    %rcx
    shrq    $1, %rcx              # rcx = (i+1)/2
    testq   %rcx, %rcx
    jz      .Lj_remainder

.Lj_vec_loop:
    # Load A[j,k] and A[j+1,k] into xmm5
    vmovsd  (%r8), %xmm5                  # load low 64 bits (A[j,k])
    vmovhpd (%r8, %r14), %xmm5, %xmm5     # load high 64 bits from A[j+1,k]
    vmulpd  %xmm4, %xmm5, %xmm5           # multiply by alpha*a_ik

    # Load C[i,j] and C[i,j+1], add, store
    vmovupd (%r9), %xmm0
    vaddpd  %xmm5, %xmm0, %xmm0
    vmovupd %xmm0, (%r9)

    # Increment pointers: j += 2
    addq    %r14, %r8            # r8 += stride_A
    addq    %r14, %r8            # r8 += 2 * stride_A
    addq    $16, %r9             # r9 += 16 (two doubles)
    decq    %rcx
    jnz     .Lj_vec_loop

.Lj_remainder:
    testq   $1, %rax              # if i is even, process j=i
    jnz     .Lend_j_loop
    vmovsd  (%r8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vmovsd  (%r9), %xmm0
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)

.Lend_j_loop:
    incq    %r15
    jmp     .Lk_loop

.Lend_k_loop:
    # Update i_n and i_m for next i
    addq    %r10, %rdi            # i_n += n
    addq    %r11, %rsi            # i_m += m
    incq    %rax
    jmp     .Louter_i

.Lend_outer_i:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

.size syrk, .-syrk
