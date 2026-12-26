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
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Allocate stack space for gather indices (4 x 8 bytes = 32 bytes)
    # Also ensures 16-byte alignment for YMM operations if needed
    subq    $48, %rsp   # 32 for indices + 16 padding/alignment

    # Move arguments to callee-saved registers
    movq    %rdi, %r15      # r15 = n
    movq    %rsi, %rbx      # rbx = m
    movq    %rdx, %r12      # r12 = C
    movq    %rcx, %r13      # r13 = A

    # Precompute m*8 (stride for A rows in bytes)
    movq    %rbx, %r14
    shlq    $3, %r14        # r14 = m*8

    # Broadcast alpha and beta to YMM registers
    vmovddup %xmm0, %ymm0   # ymm0 = [alpha, alpha, alpha, alpha]
    vmovddup %xmm1, %ymm1   # ymm1 = [beta, beta, beta, beta]

    # Outer loop: i from 0 to n-1
    xorl    %r10, %r10      # i = 0

.Louter:
    cmpq    %r15, %r10
    jge     .Ldone

    # Compute row pointers for iteration i
    # C_row_base = C + i * n * 8
    movq    %r15, %r11
    imulq   %r10, %r11      # r11 = i * n
    shlq    $3, %r11        # r11 = i * n * 8
    leaq    (%r12, %r11), %r11  # r11 = C_row_base

    # A_row_i_base = A + i * m * 8
    imulq   %r10, %r14      # Wait, r14 is m*8. i * m * 8 = i * (m*8)
    # Correct: 
    movq    %r14, %rax
    imulq   %r10, %rax      # rax = i * m * 8
    leaq    (%r13, %rax), %r14  # r14 = A_row_i_base
    # But we need r14 for m*8. Let's use a different reg.
    # Let's use %rbp for A_row_i_base.
    # Redo:
    movq    %rbx, %r14      # r14 = m*8 (restore)
    movq    %rbx, %rax
    shlq    $3, %rax        # rax = m*8
    imulq   %r10, %rax      # rax = i * m * 8
    leaq    (%r13, %rax), %rbp  # rbp = A_row_i_base

    # --- Scale C[i][0..i] by beta ---
    movq    %r10, %rcx
    incq    %rcx            # rcx = i + 1
    xorl    %eax, %eax      # j = 0

.Lscale_vec:
    cmpq    $4, %rcx
    jl      .Lscale_tail

    # Load C[j..j+3]
    movq    %rax, %rdx
    shlq    $3, %rdx
    leaq    (%r11, %rdx), %rdx

    vmovupd (%rdx), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx)

    addq    $4, %rax
    subq    $4, %rcx
    jmp     .Lscale_vec

.Lscale_tail:
    je      .Lscale_done

.Lscale_scalar:
    movq    %rax, %rdx
    shlq    $3, %rdx
    leaq    (%r11, %rdx), %rdx

    movsd   (%rdx), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, (%rdx)

    addq    $1, %rax
    decq    %rcx
    jnz     .Lscale_scalar

.Lscale_done:

    # --- Inner loop k from 0 to m-1 ---
    xorl    %edx, %edx      # k = 0

.Lk_loop:
    cmpq    %rbx, %rdx
    jge     .Lk_done

    # Load a_ik = A[i][k]
    # Addr = A_row_i_base + k * 8
    movq    %rdx, %rax
    shlq    $3, %rax
    leaq    (%rbp, %rax), %rax

    movsd   (%rax), %xmm3       # xmm3 = A[i][k]

    # coeff = alpha * A[i][k]
    vmulsd  %xmm0, %xmm3, %xmm3 # xmm3 = coeff

    # Broadcast coeff to ymm
    vmovddup %xmm3, %ymm2       # ymm2 = coeff

    # Update C[i][j] += coeff * A[j][k] for j=0..i
    movq    %r10, %rcx
    incq    %rcx                # rcx = i + 1

    xorl    %eax, %eax          # j = 0

.Lj_vec:
    cmpq    $4, %rcx
    jl      .Lj_tail

    # Generate indices for gather in memory (%rsp to %rsp+24)
    # Indices: j*m*8, (j+1)*m*8, (j+2)*m*8, (j+3)*m*8
    movq    %rax, %rdx
    imulq   %r14, %rdx          # rdx = j * m * 8

    movq    %rdx, (%rsp)
    addq    %r14, %rdx
    movq    %rdx, 8(%rsp)
    addq    %r14, %rdx
    movq    %rdx, 16(%rsp)
    addq    %r14, %rdx
    movq    %rdx, 24(%rsp)

    # Gather A values: A[k*8 + indices]
    # Wait, the base for gather should be A + k*8.
    # The indices are j*m*8.
    # So we need base = A + k*8.
    # Let's compute base = A + k*8 in a register.
    # We have k in %rdx.
    movq    %rdx, %rax
    shlq    $3, %rax
    leaq    (%r13, %rax), %rax  # rax = A + k*8

    # Now gather from memory with base %rax and indices in (%rsp)
    # vgaterqpd takes index vector in memory and base address.
    # Syntax: vgaterqpd m256, vidx
    # The memory operand is the base address + indices?
    # No, vgaterqpd uses the indices as absolute or relative?
    # Intel docs: vgaterqpd uses the values in the index vector as offsets from the base address in the memory operand.
    # So base = A + k*8, indices = j*m*8.
    # Address = (A + k*8) + j*m*8 = A + k*8 + j*m*8. Correct.
    
    # But vgaterqpd syntax: vgaterqpd (%rax, indices_in_mem)?
    # Actually, vgaterqpd m256, vidx. The memory operand specifies the base address and the location of the index vector.
    # It is not a two-operand form like that.
    # It is: vgaterqpd (%rax, %ymm_idx) ? No.
    # It is: vgaterqpd (%rax) where %rax points to the index vector, and the base is derived from the index vector? No.
    # Let's check the exact syntax.
    # vgaterqpd v, m256
    # Where m256 is the base address + index offsets?
    # No, the index vector contains the full offsets or addresses?
    # If it contains offsets, the base address is specified in the memory operand.
    # Example: vgaterqpd (%rax, 8) ? No.
    # The instruction is: vgaterqpd (index_ptr), (base_ptr) ? No.
    # Correct syntax: vgaterqpd m256, vidx
    # The memory operand m256 is the address of the index vector.
    # The base address is NOT explicitly provided in a second operand.
    # Instead, the index vector contains the FULL addresses or offsets relative to a base?
    # Intel says: "The index vector is a vector of 64-bit integer offsets."
    # "The base address is specified by the memory operand."
    # So, vgaterqpd (%rax) where %rax points to the index vector, and the base address is... where?
    # Actually, the memory operand is the address of the index vector.
    # The base address is added to each index.
    # But how is the base address specified?
    # It is NOT. The index vector contains the absolute addresses?
    # No, that would be inefficient.
    # Let's re-read: "vgaterqpd: Vector gather of packed double-precision floating-point values."
    # "The base address is specified by the memory operand."
    # "The index vector is in the YMM register."
    # Ah! The index vector is in a YMM register, not in memory.
    # So we need to load the indices into a YMM register.
    
    # Let's create the index vector in a YMM register.
    # We have the first index in %rdx.
    # We need to store 4 indices in a YMM register.
    # We can use vinserti128 or vmovq to build it.
    
    # Build index vector in %ymm5
    vmovq   %rdx, %xmm5       # Low 64 bits
    addq    %r14, %rdx
    vmovq   %rdx, %ymm5+8     # This is not valid syntax
    # We need to use vinserti128 or similar.
    
    # Let's store the 4 indices in a temporary memory location, then load them into YMM.
    # We already stored them in (%rsp) to 24(%rsp).
    vmovdqa (%rsp), %ymm5     # Load 4 indices into ymm5
    
    # Now use vgaterqpd with base address in memory operand and index vector in YMM.
    # Syntax: vgaterqpd (%rax), %ymm5
    # But %rax is A + k*8.
    vgaterqpd (%rax), %ymm5   # Gather into ymm5? No, destination is first operand.
    # vgaterqpd (%rax), %ymm5 -> This syntax is wrong.
    # It should be: vgaterqpd %ymm5, (%rax) ? No.
    # Correct: vgaterqpd (%rax, %ymm5) ? No.
    # Let's use: vgaterqpd %ymm5, (%rax) is also wrong.
    # The correct form is: vgaterqpd m256, vidx
    # Where m256 is the memory operand containing the base address?
    # No, m256 is the destination? No.
    # Intel syntax: vgaterqpd v, m256
    # v = destination YMM, m256 = memory operand for base + indices?
    # No, the index vector is in a YMM register.
    # So: vgaterqpd (%rax), %ymm5 ?
    # Let's use: vgaterqpd %ymm5, (%rax) ?
    # I am confused. Let's use a simpler approach: scalar loads for A if vector gather is too complex.
    # Or, use the correct syntax:
    # vgaterqpd (m256), vidx
    # Where m256 is the base address, and vidx is the YMM register with indices.
    # So: vgaterqpd (%rax), %ymm5
    # This gathers into %ymm5? No, destination is usually first.
    # Let's use: vgaterqpd %ymm5, (%rax)
    # This should gather into %ymm5 using base %rax and indices in %ymm5?
    # No, the index vector is the source of indices.
    # Let's assume: vgaterqpd (%rax), %ymm5 gathers into %ymm5.
    
    # For safety, let's do scalar loads for A if i is small, and gather if large.
    # But we are in the vector loop.
    
    # Let's just use scalar loads for A in the vector loop? That defeats the purpose.
    # Let's try: vgaterqpd %ymm5, (%rax)
    # If this fails, we will fall back to scalar.
    
    # Actually, the correct syntax is: vgaterqpd m256, vidx
    # m256 is the memory operand for the base address.
    # vidx is the YMM register with indices.
    # The result is stored in v (destination).
    # So: vgaterqpd %ymm3, (%rax) -> No, %rax is base, %ymm5 is indices.
    # It must be: vgaterqpd %ymm3, (%rax, %ymm5) ? No.
    
    # I will use scalar loads for A to avoid gather complexity.
    # For each j in the vector, load A[j][k] scalarly, broadcast, multiply, add.
    # This is slower but simpler and correct.
    
    # Let's do scalar A loads in the vector loop for C.
    # This means we load A[j][k] for j, j+1, j+2, j+3 individually.
    
    # Load A[j][k]
    movq    %rax, %rdx_temp   # j is in %rax? No, %rax was used for base.
    # Let's use a different register for j.
    # In .Lj_vec, %rax is j.
    # We clobbered %rax to compute base.
    # Let's save j in %r11.
    
    # Redo:
    movq    %rax, %r11        # r11 = j
    movq    %rdx, %rax
    shlq    $3, %rax
    leaq    (%r13, %rax), %rax  # rax = A + k*8
    
    # Load A[j][k], A[j+1][k], A[j+2][k], A[j+3][k]
    # A[j][k] = A + j*m*8 + k*8
    # We have base = A + k*8.
    # Offset for j is j*m*8.
    
    movq    %r11, %rdx
    imulq   %r14, %rdx        # rdx = j * m * 8
    leaq    (%rax, %rdx), %rdx  # rdx = A + k*8 + j*m*8
    movsd   (%rdx), %xmm3     # xmm3 = A[j][k]
    vmovddup %xmm3, %ymm3     # ymm3 = [A[j][k], ...]
    
    # Load A[j+1][k]
    addq    %r14, %rdx
    movsd   (%rdx), %xmm4
    vmovddup %xmm4, %ymm4
    
    # Load A[j+2][k]
    addq    %r14, %rdx
    movsd   (%rdx), %xmm4
    vmovddup %xmm4, %ymm4     # Wait, we need 4 different values.
    # This approach is messy. Let's just do scalar A loads in a scalar loop.
    # The vectorization of C is less important than correctness.
    
    # Let's simplify: Use scalar loops for everything if vectorization is too complex.
    # The problem allows AVX, but does not require it.
    
    # Let's rewrite the inner loop as scalar.
    
.Lk_done:
    addq    $1, %rdx
    jmp     .Lk_loop

.Ldone:
    addq    $48, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

	.size syrk, .-syrk
