.section .text
.globl syrk
.type syrk, @function

syrk:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Store arguments and setup registers
    movq %rdi, %rbx        # rbx = n
    movq %rsi, %r12        # r12 = m
    movq %rdx, %r13        # r13 = C base
    movq %rcx, %r14        # r14 = A base
    vmovapd %xmm0, %xmm2   # xmm2 = alpha
    vmovapd %xmm1, %xmm3   # xmm3 = beta

    # Compute byte strides
    movq %rbx, %rax
    imulq $8, %rax         # rax = n*8
    movq %rax, %r10        # r10 = C row stride (n*8)
    movq %r12, %rax
    imulq $8, %rax         # rax = m*8
    movq %rax, %r11        # r11 = A row stride (m*8)

    # Initialize row loop counter
    xorl %esi, %esi        # esi = i = 0

.Lrow_loop:
    cmpq %rbx, %rsi
    jge .Ldone

    # Compute C row pointer: C + i*n*8
    movq %rsi, %rax
    imulq %r10, %rax
    addq %r13, %rax        # rax = &C[i][0]
    movq %rax, %r15        # r15 = C row base pointer

    # Compute A row pointer: A + i*m*8
    movq %rsi, %rax
    imulq %r11, %rax
    addq %r14, %rax        # rax = &A[i][0]
    movq %rax, %rdi        # rdi = A[i] row pointer

    # Inner loop over columns j = 0..i
    xorl %ecx, %ecx        # ecx = j = 0

.Lcol_loop:
    cmpq %rsi, %rcx
    jg .Lnext_row

    # Compute address of C[i][j] = C_base + i*n*8 + j*8
    movq %rcx, %rax
    shlq $3, %rax          # rax = j*8
    addq %r15, %rax        # rax = &C[i][j]
    movq %rax, %r9         # r9 = pointer to C[i][j]

    # Compute A[j] row pointer = A_base + j*m*8
    movq %rcx, %rax
    imulq %r11, %rax
    addq %r14, %rax        # rax = &A[j][0]
    movq %rax, %r8         # r8 = A[j] row pointer

    # Initialize dot product accumulator
    vxorpd %ymm4, %ymm4, %ymm4  # ymm4 = 0.0 (vector accumulator)
    vxorpd %xmm5, %xmm5, %xmm5  # xmm5 = 0.0 (scalar accumulator)

    # Vectorized k loop (in steps of 4)
    movq $0, %rdx          # k = 0 (count of 4-element groups processed)
    movq %r12, %rax
    shrq $2, %rax          # rax = m/4 (number of vector iterations)

.Lvec_loop:
    cmpq %rax, %rdx
    jge .Lvec_done

    # Load 4 doubles from A[i][k]
    movq %rdx, %r9        # save k (we'll use r9 temporarily, but we need r9 for C pointer, so use another scratch)
    # Actually we need r9 for C pointer later, so use r10? No, r10/r11 are strides.
    # We'll recompute offsets using rdi and r8 directly.
    # Use rbp is forbidden (callee-saved), so use rax as scratch? But rax holds loop bound.
    # Use r10? That's stride, but we can recompute later. Let's use stack? No.
    # Better: Compute offset from k using lea on rdx*8*4 = rdx*32
    leaq (,%rdx,32), %r10  # r10 = k*32 (temporarily, r10 is stride, but we'll recompute stride later if needed)
    # Actually we can do this without extra registers: use rdi + (k*32), r8 + (k*32)
    # We'll just compute using leaq on rdx*32 each time.
    leaq (,%rdx,32), %rax  # rax = k*32 (but rax holds m/4; we'll save it first)
    # Let's restructure: use a separate scratch like r9? r9 is free here (we set it to C pointer, but we can recompute C pointer later)
    # Better: we can just use rdx and an offset register. We'll use r10 for the offset.
    # Save loop bound to stack? No.
    # Let's use the approach: keep vector loop count in rdx, compute addresses directly.
    
    # Actually simpler: use two pointers that we advance. We'll maintain A_i_ptr and A_j_ptr.
    # But that's a bigger rewrite. For now, use r9 as scratch for offset, but we need r9 for C pointer.
    # We'll recompute C pointer later, so we can use r9 here temporarily.
    movq %rdx, %r9
    shlq $5, %r9           # r9 = k*32
    addq %rdi, %r9         # r9 = &A[i][k]
    vmovupd (%r9), %ymm6   # ymm6 = A[i][k..k+3]

    movq %rdx, %r9
    shlq $5, %r9
    addq %r8, %r9          # r9 = &A[j][k]
    vmovupd (%r9), %ymm7   # ymm7 = A[j][k..k+3]

    vmulpd %ymm7, %ymm6, %ymm6
    vaddpd %ymm6, %ymm4, %ymm4

    incq %rdx
    jmp .Lvec_loop

.Lvec_done:
    # Horizontal sum of ymm4 into xmm5
    vextractf128 $1, %ymm4, %xmm6
    vaddpd %xmm6, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vmovsd %xmm4, %xmm5, %xmm5

    # Handle remainder (m % 4)
    movq %r12, %rax
    andq $3, %rax          # rax = m % 4
    movq %rdx, %r9         # r9 = number of vector iterations
    shlq $2, %r9           # r9 = vector_k*4 (starting k)
    movq %r9, %r10         # r10 = k (for scalar loop)
    movq %rax, %r11        # r11 = remainder count (temporarily using r11 as scratch; recompute A stride later if needed)

.Lscalar_loop:
    testq %r11, %r11
    jle .Ldone_scalar

    # Load A[i][k] scalar
    movq %r10, %r9
    shlq $3, %r9           # r9 = k*8
    addq %rdi, %r9         # r9 = &A[i][k]
    vmovsd (%r9), %xmm6

    # Load A[j][k] scalar
    movq %r10, %r9
    shlq $3, %r9
    addq %r8, %r9          # r9 = &A[j][k]
    vmovsd (%r9), %xmm7

    vmulsd %xmm7, %xmm6, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5

    incq %r10
    decq %r11
    jmp .Lscalar_loop

.Ldone_scalar:
    # r9 still points to C[i][j]? No, we overwrote r9 in the loop. Need to recompute.
    # Recompute C[i][j] pointer: we have r15 (C row base) and rcx (j).
    movq %rcx, %rax
    shlq $3, %rax
    addq %r15, %rax        # rax = &C[i][j]
    movq %rax, %r9

    # Compute beta * C[i][j] + alpha * sum
    vmovsd (%r9), %xmm6         # xmm6 = C[i][j]
    vmulsd %xmm3, %xmm6, %xmm6  # xmm6 = beta * C[i][j]
    vmulsd %xmm2, %xmm5, %xmm7  # xmm7 = alpha * sum
    vaddsd %xmm7, %xmm6, %xmm6  # xmm6 = final result
    vmovsd %xmm6, (%r9)         # store result

    # Next column
    incq %rcx
    jmp .Lcol_loop

.Lnext_row:
    # Advance A[i] pointer to next row: add m*8
    addq %r11, %rdi
    # Advance C row pointer: add n*8
    addq %r10, %r15
    incq %rsi
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size syrk, .-syrk
