.globl nrm2
.type nrm2, @function

nrm2:
    # Input: rdi = n, rsi = ptr to x
    # Output: xmm0 = sqrt(sum(x[i]^2))

    # We will not use the stack for anything critical (no callee-saved used)

    vxorpd %xmm8, %xmm8, %xmm8       # scalar accumulator (xmm8 low double)

    # If n < 4, go scalar-only
    cmp $4, %rdi
    jl .Lscalar_only

    # Process main AVX2 loop (4 doubles at a time)
    mov %rdi, %rax
    shr $2, %rax                     # rax = floor(n/4)
    vxorpd %ymm9, %ymm9, %ymm9       # accumulator 1
    vxorpd %ymm10, %ymm10, %ymm10    # accumulator 2

.Lmain_loop:
    test %rax, %rax
    jz .Lmain_done

    vmovupd (%rsi), %ymm11
    vmulpd %ymm11, %ymm11, %ymm11
    vaddpd %ymm11, %ymm9, %ymm9

    dec %rax
    jz .Lmain_done

    vmovupd 32(%rsi), %ymm11
    vmulpd %ymm11, %ymm11, %ymm11
    vaddpd %ymm11, %ymm10, %ymm10

    add $64, %rsi
    dec %rax
    jnz .Lmain_loop

.Lmain_done:
    # Combine two accumulators
    vaddpd %ymm9, %ymm10, %ymm9

    # Horizontal sum of ymm9 (4 doubles) into xmm8
    vextractf128 $1, %ymm9, %xmm11   # high 2 doubles
    vaddpd %xmm9, %xmm11, %xmm11     # low+high
    vmovsd %xmm11, %xmm8, %xmm8      # store low double of result into xmm8
    # At this point we also want the upper double of xmm11 (lane 1)
    # We'll use a shuffle to get lane 1 into lane 0
    vmovhlps %xmm11, %xmm11, %xmm12
    vaddsd %xmm12, %xmm8, %xmm8

    # Handle remainder
    mov %rdi, %rcx
    and $3, %rcx
    cmp $2, %rcx
    jl .Lrem1

    # Process 2 doubles with SSE
    vmovupd (%rsi), %xmm11
    vmulpd %xmm11, %xmm11, %xmm11
    vaddpd %xmm11, %xmm8, %xmm8
    add $16, %rsi
    sub $2, %rcx
    jz .Ldone

.Lrem1:
    # Process 1 double if needed
    test %rcx, %rcx
    jz .Ldone
    movsd (%rsi), %xmm11
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm8

    jmp .Ldone

.Lscalar_only:
    mov %rdi, %rcx
    vxorpd %xmm8, %xmm8, %xmm8
.Lscalar_loop:
    test %rcx, %rcx
    jz .Ldone
    movsd (%rsi), %xmm11
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm8
    add $8, %rsi
    dec %rcx
    jmp .Lscalar_loop

.Ldone:
    sqrtsd %xmm8, %xmm0
    ret

.size nrm2, .-nrm2
