    .text
    .globl trmv
    .type trmv, @function
trmv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # Stack aligned: ret(8) + rbp(8) + 5 pushes(40) = 56 -> need 8 more
    # Actually, 7 pushes/rbp = 56 bytes. 56 % 16 = 8. We need 16-byte alignment for AVX.
    # However, we are using unaligned loads (vmovupd) + aligned loads (vmovapd) only on 32-byte aligned stack or operands.
    # We use vmovupd to be safe.

    movq    %rdi, %r8           # r8 = n
    movq    %rsi, %r9           # r9 = L
    movq    %rdx, %r10          # r10 = x
    movq    %rcx, %r11          # r11 = y
    
    testq   %r8, %r8
    jle     .Lreturn
    
    xorq    %rax, %rax          # rax = i (row index)
    
.Lrow_loop:
    cmpq    %r8, %rax
    jge     .Lreturn
    
    # Calculate row pointers
    movq    %rax, %rbx
    imulq   %r8, %rbx           # rbx = i * n
    leaq    (%r9, %rbx, 8), %rsi # rsi = &L[i][0]
    
    # k = i + 1 (length of dot product)
    leaq    1(%rax), %rcx       # rcx = i + 1
    
    # Accumulators
    vpxor   %ymm0, %ymm0, %ymm0 # Main vector accumulator
    vpxor   %ymm1, %ymm1, %ymm1 # Second accumulator for unrolling
    vpxor   %ymm2, %ymm2, %ymm2 # Accumulator for scalar tail
    
    # Vectorized loop
    movq    %rcx, %rdx
    shrq    $3, %rdx            # rdx = k / 8 (blocks of 8)
    testq   %rdx, %rdx
    jz      .Ldot_vec4
    
    movq    %r10, %r12          # r12 = x pointer (local copy)
    
.Ldot_vec8_loop:
    vmovupd (%rsi), %ymm3
    vmovupd (%r12), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    
    vmovupd 32(%rsi), %ymm5
    vmovupd 32(%r12), %ymm6
    vmulpd  %ymm5, %ymm6, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    
    addq    $64, %rsi
    addq    $64, %r12
    decq    %rdx
    jnz     .Ldot_vec8_loop
    
    # Restore x pointer is not needed as we use local r12, but let's keep usage clean
    # Actually we modified rsi and r12. We need to track processed count.
    
    # Calculate processed count
    movq    %rcx, %rdx
    shrq    $3, %rdx
    imulq   $8, %rdx, %r13      # r13 = processed count
    
    # Handle remaining k % 8 elements
    movq    %r10, %rsi
    leaq    (%rsi, %r13, 8), %rsi # Restore L pointer approach: easier to index from base
    # Wait, simpler: Base pointers + index.
    
    # Reset pointers to base + index
    # L base was in r9 (row start), x base in r10.
    # Current index is r13.
    
    movq    %rbx, %rsi          # i * n
    leaq    (%r9, %rsi, 8), %rsi # Base of L row
    # Move L pointer to unprocessed part
    leaq    (%rsi, %r13, 8), %rsi
    leaq    (%r10, %r13, 8), %r12 # x pointer to unprocessed part
    
    movq    %rcx, %rdx
    subq    %r13, %rdx          # rdx = remaining count
    
    # Handle 4-element remainder
    cmpq    $4, %rdx
    jl      .Ldot_scalar_prep
    
    vmovupd (%rsi), %ymm3
    vmovupd (%r12), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    
    addq    $32, %rsi
    addq    $32, %r12
    subq    $4, %rdx
    addq    $4, %r13

.Ldot_scalar_prep:
    # Convert ymm0 and ymm1 to a flat sum later.
    # Now process scalar remainder using xmm2 (vaddsd fix)
    testq   %rdx, %rdx
    jz      .Ldot_done
    
.Ldot_scalar_loop:
    vmovsd  (%rsi), %xmm3
    vmulsd  (%r12), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2  # FIXED: vaddsd with xmm
    
    addq    $8, %rsi
    addq    $8, %r12
    decq    %rdx
    jnz     .Ldot_scalar_loop

.Ldot_done:
    # Combine accumulators ymm0 + ymm1 + ymm2
    vaddpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm0 # ymm2 is initialized to 0, safe to add
    
    vhaddpd %ymm0, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    vmovsd  %xmm0, (%r11, %rax, 8)
    
    incq    %rax
    jmp     .Lrow_loop

.Ldot_vec4:
    # Fallback for rows where k < 8 but could use 4 vectors
    # Simply jump to scalar prep if k < 4, else handle 4
    cmpq    $4, %rcx
    jl      .Ldot_scalar_prep_short
    
    movq    %r10, %r12
    vmovupd (%rsi), %ymm3
    vmovupd (%r12), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    
    addq    $32, %rsi
    addq    $32, %r12
    
    subq    $4, %rcx
    # rcx now has remainder. rsi/r12 are updated.
    # We need to jump to scalar loop.
    movq    %rcx, %rdx
    jmp     .Ldot_scalar_loop

.Ldot_scalar_prep_short:
    movq    %rcx, %rdx
    movq    %r10, %r12
    # rsi is already &L[i][0]
    jmp     .Ldot_scalar_prep

.Lreturn:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

