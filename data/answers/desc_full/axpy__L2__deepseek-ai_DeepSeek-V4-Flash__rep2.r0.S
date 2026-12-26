.globl axpy
.text

axpy:
    # System V AMD64 calling convention:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (const double*)
    # rdx = y (double*)
    
    # We'll process the loop using AVX2 256-bit vectors (4 doubles per iteration)
    # but fall back to scalar for the remainder.
    # We need to check n >= 4 for vector path.
    
    cmp $4, %rdi
    jl .Lscalar_loop
    
    # Vector path: process 4 elements at a time
    mov %rdi, %rax
    shr $2, %rax               # number of 4-element chunks
    shl $2, %rax               # rax = count of elements processed by vector loop
    mov %rax, %r8              # save for later
    xor %rcx, %rcx             # vector loop index (i)
    
    # Broadcast a to all 4 lanes of a YMM register
    vbroadcastsd %xmm0, %ymm1
    
.Lvector_loop:
    # Load 4 doubles from x (rsi + i*8)
    vmovupd (%rsi, %rcx, 8), %ymm2
    # Load 4 doubles from y (rdx + i*8)
    vmovupd (%rdx, %rcx, 8), %ymm3
    # ymm2 = a * x
    vmulpd %ymm1, %ymm2, %ymm2
    # ymm3 = a*x + y
    vaddpd %ymm2, %ymm3, %ymm3
    # Store back to y
    vmovupd %ymm3, (%rdx, %rcx, 8)
    
    add $4, %rcx               # i += 4
    cmp %rax, %rcx
    jl .Lvector_loop
    
    vzeroupper                 # clear upper bits of YMM registers
    
    # Process remainder with scalar loop
    mov %r8, %rcx              # start index = elements already processed
    jmp .Lscalar_loop_check
    
.Lscalar_loop:
    # Load scalar x[i]
    movsd (%rsi, %rcx, 8), %xmm1
    # Load scalar y[i]
    movsd (%rdx, %rcx, 8), %xmm2
    # y[i] = a * x[i] + y[i]
    vfmadd132sd %xmm1, %xmm2, %xmm0   # xmm0 = a*x[i] + y[i] (using FMA3)
    movsd %xmm0, (%rdx, %rcx, 8)
    inc %rcx
.Lscalar_loop_check:
    cmp %rdi, %rcx
    jl .Lscalar_loop
    
    ret

.Lscalar_loop_only:
    # fallback when n < 4 (but safe to use same loop)
    xor %rcx, %rcx
    jmp .Lscalar_loop_check
