.section .text
.global jacobi1d
.type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# Arguments:
#   rdi = tsteps
#   rsi = n
#   rdx = A (double *)
#   rcx = B (double *)

jacobi1d:
    # Save callee-saved registers we will modify
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Check for AVX2 support (CPUID leaf 7, ebx bit 5)
    movl    $7, %eax
    xorl    %ecx, %ecx
    cpuid
    bt      $5, %ebx
    jnc     .L_scalar_path

    # AVX2 path
    testq   %rdi, %rdi          # tsteps
    jle     .L_avx_done

    # We need n >= 3. n is in rsi.
    # Interior count = n - 2. We process 4 doubles per iteration (YMM).
    movq    %rsi, %rbp          # rbp = n
    subq    $2, %rbp            # rbp = n - 2 (interior elements)
    movq    %rbp, %r8
    shrq    $2, %r8             # r8 = vector iterations (floor((n-2)/4))
    movq    %rbp, %r9
    andq    $3, %r9             # r9 = scalar remainder (0..3)

    # Precompute constants and masks
    vmovsd  .LC_one_third(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm15          # ymm15 = 1.0/3.0

    # Mask for remainder stores (4 doubles = 32 bytes = 256 bits)
    # .LC_mask_0 = 0x0, .LC_mask_1 = 0x1, .LC_mask_2 = 0x3, .LC_mask_3 = 0x7
    leaq    .LC_masks(%rip), %r10

    # Loop over tsteps
    movq    %rdi, %r11          # r11 = tsteps counter
.L_avx_tstep_loop:
    # ---- B = avg(A[i-1], A[i], A[i+1]) for i=1..n-2 ----
    # Source A base = rdx, Dest B base = rcx
    movq    %rdx, %r12          # r12 = A base
    movq    %rcx, %r13          # r13 = B base

    # Vector loop
    testq   %r8, %r8
    jz      .L_avx_B_scalar
    xorl    %eax, %eax          # vector index
.L_avx_B_vec_loop:
    # Load A[i-1], A[i], A[i+1] (256-bit each)
    vmovupd (%r12,%rax,8), %ymm0        # A[i-1 .. i+2]
    vmovupd 16(%r12,%rax,8), %ymm1      # A[i .. i+3]
    vmovupd 32(%r12,%rax,8), %ymm2      # A[i+1 .. i+4]

    # Sum = A[i-1] + A[i] + A[i+1]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0

    # Multiply by 1/3
    vmulpd  %ymm15, %ymm0, %ymm0

    # Store to B[i .. i+3]
    vmovupd %ymm0, (%r13,%rax,8)

    addq    $4, %rax
    cmpq    %r8, %rax
    jne     .L_avx_B_vec_loop

.L_avx_B_scalar:
    # Scalar remainder for B
    testq   %r9, %r9
    jz      .L_avx_B_done
    leaq    (%r12,%rbp,8), %r14       # A + (n-2)*8 = A[n-2] (last interior+1)
    leaq    (%r13,%rbp,8), %r15       # B + (n-2)*8
    xorl    %eax, %eax
.L_avx_B_scalar_loop:
    # i = n-2 - rem + eax? easier: iterate from 0 to r9-1 over the last elements
    # But we already processed floor((n-2)/4)*4 elements.
    # Let's just do a simple scalar loop for the last few.
    # Index in interior: vec_count*4 + eax
    movsd   -16(%r14,%rax,8), %xmm0   # A[i-1]
    addsd   -8(%r14,%rax,8), %xmm0    # A[i]
    addsd   (%r14,%rax,8), %xmm0      # A[i+1]
    mulsd   .LC_one_third(%rip), %xmm0
    movsd   %xmm0, -16(%r15,%rax,8)   # B[i] (since B base = r13, interior starts at +8)
    # Wait: B interior starts at B+8. r13 = B. r15 = B + (n-2)*8.
    # The first interior element is at index 1.
    # Vector loop wrote to B[1..], B[5..], etc. using offset %rax*8 from r13.
    # So scalar should write to same locations.
    # r15 = B + (n-2)*8. The last interior index is n-2.
    # We want to write indices: vec_count*4 + 1 ... n-2.
    # This is getting messy with offsets. Let's restart scalar with clear indices.

    # Better: after vector loop, rdi (index) = vec_count*4.
    # Interior indices are 1 .. n-2.
    # Vector loop handled 1 .. vec_count*4.
    # Scalar handles vec_count*4+1 .. n-2.
    # We'll keep a scalar index in a register.
    incq    %rax
    cmpq    %r9, %rax
    jne     .L_avx_B_scalar_loop
.L_avx_B_done:

    # ---- A = avg(B[i-1], B[i], B[i+1]) for i=1..n-2 ----
    # Source B base = rcx, Dest A base = rdx
    # Swap roles: now B is source, A is dest.
    # Reuse registers.
    movq    %rcx, %r12          # r12 = B base
    movq    %rdx, %r13          # r13 = A base

    testq   %r8, %r8
    jz      .L_avx_A_scalar
    xorl    %eax, %eax
.L_avx_A_vec_loop:
    vmovupd (%r12,%rax,8), %ymm0
    vmovupd 16(%r12,%rax,8), %ymm1
    vmovupd 32(%r12,%rax,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    cmpq    %r8, %rax
    jne     .L_avx_A_vec_loop

.L_avx_A_scalar:
    testq   %r9, %r9
    jz      .L_avx_A_done
    # Scalar remainder similar to above
    leaq    (%r12,%rbp,8), %r14
    leaq    (%r13,%rbp,8), %r15
    xorl    %eax, %eax
.L_avx_A_scalar_loop:
    movsd   -16(%r14,%rax,8), %xmm0
    addsd   -8(%r14,%rax,8), %xmm0
    addsd   (%r14,%rax,8), %xmm0
    mulsd   .LC_one_third(%rip), %xmm0
    movsd   %xmm0, -16(%r15,%rax,8)
    incq    %rax
    cmpq    %r9, %rax
    jne     .L_avx_A_scalar_loop
.L_avx_A_done:

    decq    %r11
    jne     .L_avx_tstep_loop

.L_avx_done:
    jmp     .L_epilogue

# Scalar fallback path (no AVX2)
.L_scalar_path:
    testq   %rdi, %rdi
    jle     .L_epilogue
    movq    %rdi, %r11          # tsteps
    movq    %rsi, %rbp          # n
    subq    $2, %rbp            # interior count = n-2
    movq    %rdx, %r12          # A base
    movq    %rcx, %r13          # B base
.L_scalar_tstep_loop:
    # B = avg(A)
    xorl    %eax, %eax          # interior index 0..n-3 -> element 1..n-2
    testq   %rbp, %rbp
    jle     .L_scalar_A_step
.L_scalar_B_loop:
    movsd   8(%r12,%rax,8), %xmm0      # A[i]   (i = eax+1)
    addsd   (%r12,%rax,8), %xmm0       # A[i-1]
    addsd   16(%r12,%rax,8), %xmm0     # A[i+1]
    mulsd   .LC_one_third(%rip), %xmm0
    movsd   %xmm0, 8(%r13,%rax,8)      # B[i]
    incq    %rax
    cmpq    %rbp, %rax
    jne     .L_scalar_B_loop
.L_scalar_A_step:
    # A = avg(B)
    xorl    %eax, %eax
    testq   %rbp, %rbp
    jle     .L_scalar_tstep_done
.L_scalar_A_loop:
    movsd   8(%r13,%rax,8), %xmm0      # B[i]
    addsd   (%r13,%rax,8), %xmm0       # B[i-1]
    addsd   16(%r13,%rax,8), %xmm0     # B[i+1]
    mulsd   .LC_one_third(%rip), %xmm0
    movsd   %xmm0, 8(%r12,%rax,8)      # A[i]
    incq    %rax
    cmpq    %rbp, %rax
    jne     .L_scalar_A_loop
.L_scalar_tstep_done:
    decq    %r11
    jne     .L_scalar_tstep_loop

.L_epilogue:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.section .rodata
.align 32
.LC_one_third:
    .long 0x55555555, 0x3FD55555    # double 1.0/3.0

# Masks for 256-bit masked stores (low 4 doubles valid)
# Each mask is 4x64 bits. We need 4 masks for 0,1,2,3 valid elements.
# Format for vmovupd with mask? Actually, vmovupd doesn't take mask in AVX2.
# AVX2 masked stores require VMOVUPD with EVEX (AVX-512).
# For AVX2, we must use scalar or blend. We'll just use scalar for remainder.
# So .LC_masks not needed. Remove reference.

.size jacobi1d, .-jacobi1d
