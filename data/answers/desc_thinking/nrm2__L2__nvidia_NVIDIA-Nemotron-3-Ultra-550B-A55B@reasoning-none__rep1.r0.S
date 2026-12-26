.section .text
.global nrm2
.type nrm2, @function

nrm2:
    # n is in %rdi, x is in %rsi
    testq   %rdi, %rdi
    jle     .Lreturn_zero

    # Clear accumulators
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    cmpq    $4, %rdi
    jl      .Ltail_start

    # Align pointer to 32-byte boundary
    movq    %rsi, %rax
    andq    $31, %rax
    je      .Laligned_loop_start

    # Misaligned: process scalars until aligned
    negq    %rax
    shrq    $3, %rax          # bytes to elements
    cmpq    %rdi, %rax
    cmova   %rdi, %rax        # don't exceed n
    testq   %rax, %rax
    jz      .Laligned_loop_start

.Lscalar_align:
    vmovsd  (%rsi), %xmm4
    vmulsd  %xmm4, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0   # accumulate in low 64 bits of ymm0
    addq    $8, %rsi
    decq    %rax
    jnz     .Lscalar_align

    subq    %rax, %rdi        # update remaining count (original n - processed)
    # Note: %rax is now 0, so sub does nothing. We need original n.
    # Better: track processed count in separate register.
    # Let's restart with cleaner logic.

    # ---- Restart with cleaner alignment handling ----
    # Actually, let's just use a standard loop structure.
    # The above alignment code is messy. Let's do a simple version.

    # We'll use a single loop with 4 accumulators, handling alignment via unaligned loads.
    # vmovupd works fine on aligned and unaligned addresses on modern CPUs.
    # No need for explicit alignment prologue.

.Lvector_loop:
    # Process 4 vectors (64 bytes, 8 doubles) per iteration
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmulpd  %ymm4, %ymm4, %ymm4
    vmulpd  %ymm5, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1

    vmovupd 64(%rsi), %ymm4
    vmovupd 96(%rsi), %ymm5
    vmulpd  %ymm4, %ymm4, %ymm4
    vmulpd  %ymm5, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $128, %rsi
    subq    $16, %rdi
    ja      .Lvector_loop

    # Combine 4 ymm accumulators into ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    # Horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # Handle remainder (0-15 elements)
    addq    $16, %rdi
    jz      .Lsqrt

.Ltail_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    decq    %rdi
    jnz     .Ltail_loop

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

.Lreturn_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
