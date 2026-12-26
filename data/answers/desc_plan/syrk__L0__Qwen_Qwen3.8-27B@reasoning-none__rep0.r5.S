	.section .text
	.globl syrk
	.type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# System V AMD64 ABI:
# %rdi = n
# %rsi = m
# %xmm0 = alpha
# %xmm1 = beta
# %rdx = C
# %rcx = A

syrk:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments to callee-saved or safe registers
    movq    %rdi, %r15      # r15 = n
    movq    %rsi, %rbx      # rbx = m
    movq    %rdx, %r12      # r12 = C
    movq    %rcx, %r13      # r13 = A

    # Allocate stack space for potential alignment or spills if needed
    # We need stack space for vgatherqpd indices (4 * 8 = 32 bytes)
    # We'll align to 32 bytes to be safe and clean.
    subq    $32, %rsp       # 32 bytes for indices, rsp was 16-aligned, now 16-aligned?
    # Pushes 6 * 8 = 48 bytes. 48 is divisible by 16.
    # So %rsp was 16-aligned. subq $32 keeps it 16-aligned.
    # vgatherqpd needs 32 bytes.

    # Save alpha and beta to dedicated registers
    # %xmm5 = alpha
    # %xmm6 = beta
    vmovsd  %xmm0, %xmm5    # xmm5 = alpha
    vmovsd  %xmm1, %xmm6    # xmm6 = beta

    # Precompute m * 8 (stride for A rows in bytes)
    # %r10 = m * 8 (caller saved, free to use)
    movq    %rbx, %r10
    shlq    $3, %r10        # r10 = m * 8

    # Outer loop: i from 0 to n-1
    xorl    %r14, %r14      # r14 = i = 0

.Louter:
    cmpq    %r15, %r14
    jge     .Ldone

    # Compute row pointers for iteration i
    # C_row_base = C + i * n * 8
    # %r11 = i * n * 8
    movq    %r15, %r11
    imulq   %r14, %r11      # r11 = i * n
    shlq    $3, %r11        # r11 = i * n * 8
    leaq    (%r12, %r11), %r11  # r11 = C_row_base

    # A_row_i_base = A + i * m * 8
    # %rax = i * m * 8
    movq    %r14, %rax
    imulq   %r10, %rax      # rax = i * m * 8
    leaq    (%r13, %rax), %rax  # rax = A_row_i_base
    movq    %rax, %rbp      # rbp = A_row_i_base (using rbp as temp GP)

    # --- Scale C[i][0..i] by beta ---
    # beta is in %xmm6. Broadcast to %ymm7.
    vmovddup %xmm6, %ymm7   # ymm7 = [beta, beta, beta, beta]

    movq    %r14, %rcx
    incq    %rcx            # count = i + 1
    xorl    %eax, %eax      # offset = 0

.Lscale_vec:
    cmpq    $4, %rcx
    jl      .Lscale_tail

    leaq    (%r11, %rax, 8), %rdx
    vmovupd (%rdx), %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)

    addq    $4, %rax
    subq    $4, %rcx
    jmp     .Lscale_vec

.Lscale_tail:
    je      .Lscale_done

.Lscale_scalar:
    leaq    (%r11, %rax, 8), %rdx
    movsd   (%rdx), %xmm0
    mulsd   %xmm6, %xmm0
    movsd   %xmm0, (%rdx)

    addq    $1, %rax
    decq    %rcx
    jnz     .Lscale_scalar

.Lscale_done:

    # --- Inner loop k from 0 to m-1 ---
    xorl    %r11, %r11      # r11 = k = 0

.Lk_loop:
    cmpq    %rbx, %r11
    jge     .Lk_done

    # Load a_ik = A[i][k]
    # Addr = A_row_i_base + k * 8
    leaq    (%rbp, %r11, 8), %rdx
    movsd   (%rdx), %xmm0   # xmm0 = A[i][k]

    # coeff = alpha * A[i][k]
    vmulsd  %xmm5, %xmm0, %xmm0  # xmm0 = coeff

    # Update C[i][j] += coeff * A[j][k] for j=0..i
    # We will process 4 elements at a time using AVX.
    # We need to gather A[j][k] values.
    # A[j][k] = A + (j * m + k) * 8
    
    # Prepare gather indices.
    # We will use a stack buffer at (%rsp) to store 4 64-bit indices.
    # The indices for vgatherqpd are absolute offsets from the base address?
    # No, vgatherqpd uses the values in the index register as offsets from the base address provided in the memory operand.
    # Syntax: vgatherqpd %ymm_indices, (base), %ymm_dest
    # The indices are 4 64-bit integers.
    
    # Let's set up the indices for the first block of 4 j's.
    # j starts at 0.
    # indices: 0, m*8, 2m*8, 3m*8 ?
    # No, the address is A + (j*m + k)*8 = A + k*8 + j*m*8.
    # So base = A + k*8.
    # Offsets = j * m * 8.
    
    # Compute base = A + k*8
    leaq    (%r13, %r11, 8), %rdx  # rdx = A + k*8 (Base for gather)
    
    # Loop j from 0 to i
    movq    %r14, %rcx
    incq    %rcx            # count = i + 1
    xorl    %eax, %eax      # j = 0 (element index, not byte offset)

.Lj_vec:
    cmpq    $4, %rcx
    jl      .Lj_tail

    # Generate indices for 4 j values: j, j+1, j+2, j+3
    # Offset0 = j * m * 8
    # Offset1 = (j+1) * m * 8
    # Offset2 = (j+2) * m * 8
    # Offset3 = (j+3) * m * 8
    
    # We can compute these and store in (%rsp).
    
    # Let's use %r9, %r10 (m*8), %rax (j)
    # We need a temp register for calculations. %r8, %r9 are available.
    
    # idx0 = rax * r10
    movq    %rax, %r9
    imulq   %r10, %r9       # r9 = j * m * 8
    movq    %r9, (%rsp)     # Store index 0
    
    # idx1 = idx0 + r10
    addq    %r10, %r9
    movq    %r9, 8(%rsp)    # Store index 1
    
    # idx2 = idx1 + r10
    addq    %r10, %r9
    movq    %r9, 16(%rsp)   # Store index 2
    
    # idx3 = idx2 + r10
    addq    %r10, %r9
    movq    %r9, 24(%rsp)   # Store index 3
    
    # Now gather A values into %ymm1
    # vgatherqpd %ymm_indices, (base), %ymm_dest
    # Note: The indices are in memory at (%rsp). The base is in %rdx.
    vgatherqpd (%rsp), (%rdx), %ymm1   # ymm1 = [A[j][k], A[j+1][k], A[j+2][k], A[j+3][k]]
    
    # Load 4 C values
    leaq    (%r11, %rax, 8), %rdx
    vmovupd (%rdx), %ymm2   # ymm2 = C[i][j..j+3]
    
    # Broadcast coeff to ymm
    vmovddup %xmm0, %ymm3   # ymm3 = coeff
    
    # Compute coeff * A_vec
    vmulpd  %ymm1, %ymm3, %ymm3 # ymm3 = coeff * A_vec
    
    # Add to C_vec
    vaddpd  %ymm3, %ymm2, %ymm2 # ymm2 = C_vec + coeff * A_vec
    
    # Store back to C
    vmovupd %ymm2, (%rdx)
    
    addq    $4, %rax
    subq    $4, %rcx
    jmp     .Lj_vec

.Lj_tail:
    je      .Lj_done

.Lj_scalar:
    # Handle remaining 1-3 elements
    # j is in %rax
    # C[i][j] += coeff * A[j][k]
    
    # C[i][j] address
    leaq    (%r11, %rax, 8), %rdx
    
    # A[j][k] address
    movq    %rax, %r9
    imulq   %rbx, %r9       # r9 = j * m
    addq    %r11, %r9       # r9 = j * m + k
    shlq    $3, %r9
    leaq    (%r13, %r9), %r9 # r9 = &A[j][k]
    
    movsd   (%r9), %xmm1    # A[j][k]
    vmulsd  %xmm0, %xmm1, %xmm1  # xmm1 = coeff * A[j][k]
    
    movsd   (%rdx), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdx)
    
    addq    $1, %rax
    decq    %rcx
    jnz     .Lj_scalar

.Lj_done:
    addq    $1, %r11
    jmp     .Lk_loop

.Lk_done:
    addq    $1, %r14
    jmp     .Louter

.Ldone:
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

	.size syrk, .-syrk
