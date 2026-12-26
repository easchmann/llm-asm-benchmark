	.section .text
	.globl syrk
	.type syrk, @function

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
    pushq   %r9

    # Allocate stack space for index buffer (32 bytes for 4 64-bit ints)
    # Align to 32 bytes
    subq    $64, %rsp
    andq    $-32, %rsp

    # Arguments:
    # %rdi = n
    # %rsi = m
    # %xmm0 = alpha
    # %xmm1 = beta
    # %rdx = C
    # %rcx = A

    # Move arguments to callee-saved/working registers
    movq    %rdi, %r15      # r15 = n
    movq    %rsi, %rbx      # rbx = m
    movq    %rdx, %r12      # r12 = C
    movq    %rcx, %r13      # r13 = A

    # Convert alpha and beta to YMM (broadcast)
    # %xmm0 has alpha, %xmm1 has beta
    vmovupd %xmm0, %ymm0    # ymm0 = alpha (broadcast to 4 lanes)
    vmovupd %xmm1, %ymm1    # ymm1 = beta (broadcast to 4 lanes)

    # Pre-compute stride for A: m * 8
    movq    %rbx, %r10      # r10 = m
    shll    $3, %r10        # r10 = m * 8
    # Store m*8 in a memory location for broadcasting later?
    # Or broadcast directly from memory if we keep it.
    # We'll use a scalar register for m*8: %r11 = m*8?
    # Actually, we need m*8 for index generation.
    # Let's store m*8 in %r11.
    movq    %r10, %r11      # r11 = m * 8

    # Outer loop: i = 0 to n-1
    xorl    %r14d, %r14d    # i = 0
.Louter_loop:
    cmpq    %r15, %r14      # i < n?
    jge     .Lend

    # Compute C row pointer: C + i * n * 8
    movq    %r15, %r9
    mulq    %r14            # r9 = n * i
    shll    $3, %r9         # r9 = n * i * 8
    leaq    (%r12, %r9), %r9  # r9 = C + i * n * 8

    # Compute A row pointer for A[i][k]: A + i * m * 8
    movq    %rbx, %r10
    mulq    %r14            # r10 = m * i
    shll    $3, %r10        # r10 = m * i * 8
    leaq    (%r13, %r10), %r10 # r10 = A + i * m * 8

    # Step 1: Scale C[i][0..i] by beta
    # Count = i + 1
    incq    %r14            # Temporarily use r14 for count? No, r14 is i.
    # Let's use a temporary register for count.
    # We have %rax available.
    movq    %r14, %rax
    decq    %rax            # rax = i (we incremented, so dec gives i again? No.)
    # Wait, r14 is i. Count is i+1.
    # Let's just use r14+1 for loop bounds.
    # Scale loop: j = 0 to i
    # We'll vectorize in blocks of 4.
    
    # Save i for later use
    movq    %r14, %r12      # No, r12 is C. Use %rax for i_temp?
    # Let's use %r11 for stride, %rax for temp.
    # Actually, I already used r11 for stride.
    # Let's use %r14 for i.
    # Count = i + 1.
    # Let's do the scaling loop.
    
    # Initialize j = 0
    xorl    %r10d, %r10d    # j = 0 (using r10 as temp, we'll restore/reuse)
    # Wait, r10 was A row pointer. We need A row pointer later.
    # Let's use %rax for j in scaling.
    xorl    %eax, %eax      # j = 0
    movq    %r14, %rcx      # rcx = i (limit)
    incq    %rcx            # rcx = i + 1 (count)
    
    # Vector loop for scaling
.Lscale_vec:
    cmpq    $4, %rcx
    jl      .Lscale_tail
    # Load 4 doubles from C + r9 + rax*8
    movq    %rax, %r8
    shll    $3, %r8
    leaq    (%r9, %r8), %r8 # r8 = C + i*n*8 + j*8
    vmovupd (%r8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r8)
    addq    $4, %rax
    subq    $4, %rcx
    jmp     .Lscale_vec
.Lscale_tail:
    cmpq    $0, %rcx
    je      .Lscaling_done
    # Scalar tail
.Lscale_scalar:
    movq    %rax, %r8
    shll    $3, %r8
    leaq    (%r9, %r8), %r8
    movsd   (%r8), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, (%r8)
    addq    $1, %rax
    decq    %rcx
    jnz     .Lscale_scalar
.Lscaling_done:

    # Step 2: Update loop k = 0 to m-1
    xorl    %r10d, %r10d    # k = 0
.Lk_loop:
    cmpq    %rbx, %r10      # k < m?
    jge     .Lend_outer

    # Load a_ik = A[i][k]
    # A[i][k] is at r10 (which is A + i*m*8) + k*8
    movq    %r10, %r8       # Wait, r10 is k? No, r10 is k index.
    # We stored A row base in ... wait.
    # In .Louter_loop, we computed A row base and stored in %r10.
    # Then we used %r10 for k loop? No.
    # Let's re-trace registers.
    # r13 = A base
    # r14 = i
    # r12 = C base
    # rbx = m
    # r15 = n
    # r11 = m*8
    #
    # In .Louter_loop:
    #   r10 was used to compute A row base: leaq (%r13, %r10), %r10
    #   So r10 = A + i*m*8
    #
    # Then for k loop, I used r10 as the loop counter?
    #   xorl %r10d, %r10d  -> This overwrote A row base!
    #
    # Fix: Use a different register for k loop.
    # Let's use %rax for k loop? No, rax was used in scaling tail.
    # Let's use %r9 for k loop? No, r9 is C row base.
    # Let's use %r14 for i, and we need a new reg for k.
    # We have %r12 (C), %r13 (A), %r14 (i), %r15 (n), %rbx (m), %r11 (m*8).
    # %r9 has C row base.
    # %r10 has A row base (but I overwrote it).
    #
    # Let's re-compute A row base and store in a safe place.
    # We'll use %r10 for A row base, and use %rax for k loop.
    
    # Re-compute A row base to %r10
    movq    %rbx, %r8
    mulq    %r14            # r8 = m * i
    shll    $3, %r8         # r8 = m * i * 8
    leaq    (%r13, %r8), %r10 # r10 = A + i*m*8

    # k loop using %rax
    xorl    %eax, %eax      # k = 0
.Lk_loop2:
    cmpq    %rbx, %rax      # k < m?
    jge     .Lend_outer

    # Load a_ik = A[i][k]
    # Address: r10 + k*8
    movq    %rax, %r8
    shll    $3, %r8
    leaq    (%r10, %r8), %r8
    movsd   (%r8), %xmm3    # xmm3 = A[i][k]
    
    # Compute coeff = alpha * a_ik
    # ymm0 = alpha
    vmulpd  %xmm0, %xmm3, %xmm3 # xmm3 = alpha * A[i][k] (only low 64 bits valid, but vmulpd with xmm source operates on 128 bits? 
                                 # Actually, vmulpd with xmm source is 128-bit. We want scalar multiply.
                                 # Let's use vmulsd.
    
    # Redo:
    movsd   (%r8), %xmm3    # xmm3 = A[i][k]
    vmulsd  %xmm0, %xmm3, %xmm3 # xmm3 = alpha * A[i][k]
    # Broadcast coeff to YMM for vector operations
    vinsertf128 $1, $0, %xmm3, %xmm3, %ymm3? 
    # No, vinsertf128 syntax is vinsertf128 imm8, xmm1, xmm2, ymm.
    # We want to broadcast low 64 bits to all 4 lanes? 
    # Actually, for FMA-like ops, we can use vmulpd if we have a vector.
    # But we have a scalar coeff. We can broadcast it to YMM.
    # vpshufd or vpbroadcastd? 
    # Simpler: Use vmovapd to load, or just use scalar in the tail and vector in main.
    # For the vector part, we need coeff in a YMM register.
    # Let's broadcast xmm3 to ymm3.
    vinsertf128 $1, %xmm3, %xmm3, %ymm3
    # Now ymm3 has coeff in all 4 lanes? 
    # vinsertf128 $1, xmm, xmm, ymm puts xmm in high 128 bits of ymm.
    # The low 128 bits of ymm come from the first xmm argument? 
    # Actually, `vinsertf128 imm8, xmm1, xmm2, ymm` 
    # If imm8 is 1, ymm[128:256] = xmm1, ymm[0:128] = ymm[0:128] (original).
    # This is not a broadcast.
    # To broadcast a 64-bit value to all 4 lanes:
    # We can use `vpbroadcastq` if we have it in memory or a register.
    # Or `vpmovzxdq` + `vpbroadbcastd`? 
    # Simpler: Store coeff to a temp memory location and use `vpbroadcastq`.
    # Or use `vmovq` + `vpshufd`?
    # Let's use a stack slot for broadcast.
    
    # Let's use a different approach: 
    # In the inner j loop, we load A_vec, then multiply by coeff.
    # We can use `vmulpd` if coeff is in a YMM.
    # Let's broadcast coeff to YMM using `vpbroadcastq`.
    # We need the value in a memory location or a 64-bit part of a YMM.
    # `vpbroadcastq ymm, xmm/m64`
    # So we can store coeff in a memory location (e.g., on stack) and broadcast.
    # Or, since we have %xmm3, we can do:
    # vmovq %xmm3, -8(%rsp)  # store 64-bit value
    # vpbroadcastq -8(%rsp), %ymm3
    
    # Let's do that.
    subq    $8, %rsp        # Make room? No, we already allocated 64. 
    # We have 64 bytes. Let's use -8(%rsp) for coeff.
    vmovq   %xmm3, -8(%rsp)
    vpbroadcastq -8(%rsp), %ymm3 # ymm3 = coeff (broadcast)

    # Inner j loop: update C[i][0..i]
    # C row base is in %r9
    # Count = i + 1
    movq    %r14, %rcx      # rcx = i
    incq    %rcx            # rcx = i + 1
    
    # Vector loop for update
    # We need to gather A[0..i][k]
    # Base address for A gather: A + k*8
    # Let's compute base: A + k*8
    movq    %rax, %r8       # r8 = k
    shll    $3, %r8         # r8 = k * 8
    leaq    (%r13, %r8), %r8 # r8 = A + k*8
    
    # Initialize index vector for gather
    # Indices: 0, m*8, 2*m*8, 3*m*8
    # We have m*8 in %r11.
    # We need a YMM with 0, m*8, 2*m*8, 3*m*8.
    # We can generate this using vpaddq.
    # Start with 0, m*8, 2*m*8, 3*m*8.
    # Let's use %ymm2 for indices.
    # Initialize ymm2 to 0.
    vpxorq  %ymm2, %ymm2
    # Broadcast m*8 to a YMM for stride
    # We have m*8 in %r11. Store to memory? Or use vpbroadcastq?
    # We can store m*8 to memory and broadcast.
    # Or, since we have -8(%rsp) used for coeff, let's use another slot.
    # Let's use -16(%rsp) for m*8.
    vmovq   %r11, -16(%rsp)
    vpbroadcastq -16(%rsp), %ymm4 # ymm4 = m*8 (broadcast)
    
    # Now, to get indices 0, m*8, 2*m*8, 3*m*8:
    # We can do:
    # ymm_idx = ymm4 * [0, 1, 2, 3]
    # We need a constant [0, 1, 2, 3] in a YMM.
    # Let's hardcode it or generate it.
    # vpmovzxdq + vpshufd? 
    # Simpler: Use a pre-computed constant or generate.
    # Let's generate [0, 1, 2, 3] in %ymm5.
    # We can use `vpcastqpd` + `vpaddq`? 
    # Or just hardcode the vector.
    # For simplicity, let's use a scalar loop for the first few or use a trick.
    # Actually, we can do:
    # ymm5 = [0, 1, 2, 3]
    # This is a common constant. Let's assume we can load it from a data section.
    # But we can't easily. Let's generate it.
    # vpmovzxdq %xmm... 
    # Let's use a simpler method: 
    # Since we are doing this for each k, and i is fixed, we can pre-compute the index vector for each block of 4.
    # But the index vector depends on the block start.
    # Let's use a stack buffer for indices as in the plan, to avoid complex generation.
    # The plan mentioned using stack buffer for gather indices if needed.
    # Let's use the stack buffer at (%rsp) (32 bytes) for 4 indices.
    
    # j loop
    xorl    %r10d, %r10d    # j = 0 (using r10 as temp)
.Lj_loop_vec:
    cmpq    $4, %rcx
    jl      .Lj_tail
    # Compute 4 addresses for A: A + k*8 + (j+0)*m*8, ...
    # We have r8 = A + k*8
    # We have r11 = m*8
    # We have r10 = j
    # Addresses:
    #   r8 + r10*m*8
    #   r8 + (r10+1)*m*8
    #   r8 + (r10+2)*m*8
    #   r8 + (r10+3)*m*8
    # Store these 4 addresses in (%rsp) to (rsp+24)
    
    # Compute base offset
    movq    %r10, %r8_temp? # No r8_temp.
    # Let's use %r12 for temp? No, r12 is C.
    # Use %rax? rax is k.
    # Use %r14? r14 is i.
    # We have %r9 (C row), %r13 (A), %r10 (j), %r11 (m*8), %r8 (A+k*8).
    # We need a temp. Let's use %rax (k) but we need k later? 
    # We can reload k if needed, or use another reg.
    # Let's use %r12 for temp? No.
    # Let's use the fact that we can compute offsets incrementally.
    
    # Let's store the 4 addresses in stack.
    # Offset0 = j * m*8
    # Offset1 = (j+1) * m*8
    # etc.
    
    # Compute j * m*8
    movq    %r10, %r12      # r12 = j (temp)
    mulq    %r11            # r12 = j * m*8
    leaq    (%r8, %r12), %r12 # r12 = A + k*8 + j*m*8
    movq    %r12, (%rsp)    # Store addr0
    addq    %r11, %r12
    movq    %r12, 8(%rsp)   # Store addr1
    addq    %r11, %r12
    movq    %r12, 16(%rsp)  # Store addr2
    addq    %r11, %r12
    movq    %r12, 24(%rsp)  # Store addr3
    
    # Gather A values
    vgatherqpd (%rsp), %ymm2 # ymm2 = A[j][k], A[j+1][k], ...
    
    # Multiply by coeff
    vmulpd  %ymm2, %ymm3, %ymm2 # ymm2 = coeff * A_vec
    
    # Load C values
    # C + i*n*8 + j*8
    movq    %r10, %r12
    shll    $3, %r12
    leaq    (%r9, %r12), %r12 # r12 = C + i*n*8 + j*8
    vmovupd (%r12), %ymm4
    vaddpd  %ymm2, %ymm4, %ymm4
    vmovupd %ymm4, (%r12)
    
    # Update j
    addq    $4, %r10
    subq    $4, %rcx
    jmp     .Lj_loop_vec
.Lj_tail:
    cmpq    $0, %rcx
    je      .Lj_done
.Lj_tail_scalar:
    # Scalar update
    # Load A[j][k]
    movq    %r10, %r12
    mulq    %r11            # r12 = j * m*8
    leaq    (%r8, %r12), %r12 # r12 = A + k*8 + j*m*8
    movsd   (%r12), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4 # xmm4 = coeff * A[j][k]
    
    # Load C[j]
    movq    %r10, %r12
    shll    $3, %r12
    leaq    (%r9, %r12), %r12
    movsd   (%r12), %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, (%r12)
    
    addq    $1, %r10
    decq    %rcx
    jnz     .Lj_tail_scalar
.Lj_done:
    addq    $1, %rax        # k++
    jmp     .Lk_loop2
.Lend_outer:
    incq    %r14            # i++
    jmp     .Louter_loop
.Lend:
    # Epilogue
    addq    $32, %rsp       # Restore alignment (we did sub 64, and 8 for coeff, so 72? 
    # Wait, we did sub 64. Then we used -8(%rsp) and -16(%rsp). 
    # We didn't change rsp further. So add 64.
    addq    $64, %rsp
    popq    %r9
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 8
    .Lcoeff_slot: .quad 0
    .Lstride_slot: .quad 0
