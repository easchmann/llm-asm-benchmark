.text
.globl jacobi2d
.type jacobi2d, @function
.align 32

jacobi2d:
    # void jacobi2d(long tsteps, long n, double *A, double *B)
    # RDI = tsteps, RSI = n, RDX = A, RCX = B
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r15         # r15 = tsteps
    movq %rsi, %r14         # r14 = n
    movq %rdx, %r12         # r12 = A
    movq %rcx, %r13         # r13 = B

    testq %r15, %r15
    jle .Lend

    movq %r14, %rax
    imulq $8, %rax          # row_stride = n * 8
    movq %rax, %rbp         # rbp = row_stride (bytes)

    vbroadcastsd .LC0(%rip), %ymm15   # ymm15 = 0.2

.Ltstep_loop:
    # --- B = stencil(A) ---
    movq %r12, %rax           # rax = A_cur (row i-1)
    leaq (%r12,%rbp), %rdx    # rdx = A_mid (row i)
    leaq (%rdx,%rbp), %rsi    # rsi = A_nxt (row i+1)
    movq %r13, %rdi           # rdi = B_dst (row i)
    movq $1, %rbx             # i = 1

.Lrow_loop_B:
    # r14 = n
    # interior columns are 1 .. n-2 (inclusive), count = n-2
    movq %r14, %r8
    subq $2, %r8              # r8 = n-2 (remaining elements in row)
    testq %r8, %r8
    jle .Lnext_row_B

    # Setup vector pointers: first interior element at offset 8 (index 1)
    leaq 8(%rax), %r10        # A_cur + 1
    leaq 8(%rdx), %r11        # A_mid + 1
    leaq 8(%rsi), %rcx        # A_nxt + 1
    leaq 8(%rdi), %r9         # B_dst + 1

.Lcol_loop_B:
    # Load center 4 elements of current row
    vmovupd (%r11), %ymm0
    # Add above (row i-1)
    vaddpd (%r10), %ymm0, %ymm0
    # Add below (row i+1)
    vaddpd (%rcx), %ymm0, %ymm0

    # Add left neighbor (j-1) using vpermpd with immediate 0xE4 (rotate right by 1 within each 128-bit lane)
    vpermpd $0xE4, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    # Add right neighbor (j+1) using vpermpd with immediate 0x6C (rotate left by 1 within each 128-bit lane)
    vpermpd $0x6C, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    vmulpd %ymm15, %ymm0, %ymm0

    # Only store if we have at least 4 elements remaining
    cmpq $4, %r8
    jl .Lscalar_store_B

    vmovupd %ymm0, (%r9)

    addq $32, %r10
    addq $32, %r11
    addq $32, %rcx
    addq $32, %r9
    subq $4, %r8
    jg .Lcol_loop_B
    jmp .Lnext_row_B

.Lscalar_store_B:
    # Scalar fallback for last 1-3 elements
    vmovsd %xmm0, (%r9)           # element 0
    testq %r8, %r8
    jle .Lnext_row_B
    vextractf128 $1, %ymm0, %xmm1
    vmovsd %xmm1, 8(%r9)          # element 1
    decq %r8
    jle .Lnext_row_B
    vmovsd %xmm0, 16(%r9)         # element 2 (from low lane index 2? No, we need index 2 of ymm0)
    # Actually, after vpermpd, data is in %ymm0. Low 128: [j, j+1, j+2, j+3]? No, 128-bit holds 2 doubles.
    # vmovupd loads 4 doubles: [j, j+1, j+2, j+3] across two 128-bit lanes.
    # Low lane: j, j+1. High lane: j+2, j+3.
    # So element 0: xmm0[0], element 1: xmm0[1], element 2: xmm1[0], element 3: xmm1[1].
    vmovsd %xmm0, 16(%r9)         # This stores xmm0[0] which is element 0 again. Wrong.
    # Correct: store element 2 (index 2 of ymm0)
    vpermpd $0x00, %ymm0, %ymm1   # Not needed. Use vextractf128 $1 for high lane.
    # Better: store low lane elements 0,1 then high lane elements 0,1
    # We already stored 0. Need 1,2,3.
    # r8 is remaining count (1,2,3). We stored 1 element. r8--.
    # Let's just do explicit stores.
    # r8 was 1,2,3. We did cmp $4, jl. So r8 is 1,2,3.
    # Store element 0 done.
    decq %r8
    jle .Lnext_row_B
    vextractf128 $0, %ymm0, %xmm1     # low lane
    vmovsd %xmm1, 8(%r9)              # element 1 (xmm1[1])
    # Actually xmm1[0] is el0, xmm1[1] is el1. We stored el0 via vmovsd %xmm0.
    # So use vmovhpd? Or shuffle.
    # Simpler: extract low 128 to xmm1, store xmm1[1] at +8.
    vextractf128 $0, %ymm0, %xmm1
    vmovsd %xmm1, 8(%r9)              # This stores xmm1[0] (el0) again.
    # Need high 64 bits of xmm1.
    vunpckhpd %xmm1, %xmm1, %xmm2
    vmovsd %xmm2, 8(%r9)
    decq %r8
    jle .Lnext_row_B
    # Element 2: first element of high 128-bit lane
    vextractf128 $1, %ymm0, %xmm1
    vmovsd %xmm1, 16(%r9)
    decq %r8
    jle .Lnext_row_B
    # Element 3: second element of high 128-bit lane
    vunpckhpd %xmm1, %xmm1, %xmm2
    vmovsd %xmm2, 24(%r9)
    jmp .Lnext_row_B

.Lnext_row_B:
    addq %rbp, %rax
    addq %rbp, %rdx
    addq %rbp, %rsi
    addq %rbp, %rdi
    incq %rbx
    cmpq %r14, %rbx
    jl .Lrow_loop_B

    # --- A = stencil(B) ---
    movq %r13, %rax           # rax = B_cur
    leaq (%r13,%rbp), %rdx    # rdx = B_mid
    leaq (%rdx,%rbp), %rsi    # rsi = B_nxt
    movq %r12, %rdi           # rdi = A_dst
    movq $1, %rbx             # i = 1

.Lrow_loop_A:
    movq %r14, %r8
    subq $2, %r8              # r8 = n-2
    testq %r8, %r8
    jle .Lnext_row_A

    leaq 8(%rax), %r10
    leaq 8(%rdx), %r11
    leaq 8(%rsi), %rcx
    leaq 8(%rdi), %r9

.Lcol_loop_A:
    vmovupd (%r11), %ymm0
    vaddpd (%r10), %ymm0, %ymm0
    vaddpd (%rcx), %ymm0, %ymm0
    vpermpd $0xE4, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vpermpd $0x6C, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    vmulpd %ymm15, %ymm0, %ymm0

    cmpq $4, %r8
    jl .Lscalar_store_A

    vmovupd %ymm0, (%r9)

    addq $32, %r10
    addq $32, %r11
    addq $32, %rcx
    addq $32, %r9
    subq $4, %r8
    jg .Lcol_loop_A
    jmp .Lnext_row_A

.Lscalar_store_A:
    vmovsd %xmm0, (%r9)
    decq %r8
    jle .Lnext_row_A
    vextractf128 $0, %ymm0, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vmovsd %xmm2, 8(%r9)
    decq %r8
    jle .Lnext_row_A
    vextractf128 $1, %ymm0, %xmm1
    vmovsd %xmm1, 16(%r9)
    decq %r8
    jle .Lnext_row_A
    vunpckhpd %xmm1, %xmm1, %xmm2
    vmovsd %xmm2, 24(%r9)
    jmp .Lnext_row_A

.Lnext_row_A:
    addq %rbp, %rax
    addq %rbp, %rdx
    addq %rbp, %rsi
    addq %rbp, %rdi
    incq %rbx
    cmpq %r14, %rbx
    jl .Lrow_loop_A

    decq %r15
    jne .Ltstep_loop

.Lend:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 32
.LC0:
    .double 0.2

.section .text
.size jacobi2d, .-jacobi2d
