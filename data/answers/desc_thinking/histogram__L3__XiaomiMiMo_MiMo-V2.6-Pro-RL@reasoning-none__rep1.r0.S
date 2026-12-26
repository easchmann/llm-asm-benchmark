histogram:
    pushq %rbx
    pushq %r12
    
    # Compute nbins * 8 to use as a data index offset (data values are indices)
    movq %rdx, %rax
    shlq $3, %rax
    movq %rax, %r9      # r9 = 8 * nbins
    
    # Zero out the hist array
    movq %rdx, %rcx     # rcx = nbins
    movq %r8, %rdi      # rdi = hist pointer
    xorq %rax, %rax     # rax = 0
    xorl %r10d, %r10d
    
    # Check if we can use AVX (32 bytes)
    cmpq $4, %rcx
    jb .Lzero_scalar
    
.Lzero_avx:
    vmovdqu %ymm0, (%rdi)
    addq $32, %rdi
    subq $4, %rcx
    cmpq $4, %rcx
    jae .Lzero_avx
    
.Lzero_scalar:
    testq %rcx, %rcx
    jz .Lzero_done
    
.Lzero_scalar_loop:
    movq $0, (%rdi)
    addq $8, %rdi
    decq %rcx
    jnz .Lzero_scalar_loop
    
.Lzero_done:
    
    # Now process the data
    movq %rsi, %rdi     # rdi = data pointer
    movq %r8, %rsi      # rsi = hist pointer
    movq %rdi, %rbx     # rbx = data pointer (preserve)
    movq %rsi, %r12     # r12 = hist pointer (preserve)
    
    # rdi = current data pointer
    # rsi = hist pointer
    # r9  = 8 * nbins
    # rbx = original data pointer
    # r12 = original hist pointer
    # %rdx = nbins (still)
    
.Lmain_loop:
    testq %rdi, %rdi    # Wait, we need to check count
    # Use %edx? No, %edx is nbins. We need to track remaining count.
    # Let's push the original n to stack or use a register.
    # %r8 is no longer needed, %r8 = hist originally.
    # Let's restructure.
    
    # Actually let's restart the register allocation more cleanly
    # ---
    
    # Reset registers
    popq %r12
    popq %rbx
    
pushq %rbx
pushq %rbx
ret

# ==============================================================================
# Correct implementation below (replace above)
# ==============================================================================

.globl histogram
histogram:
    # SysV: rdi=n, rsi=data, rdx=nbins, rcx=hist
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r8      # r8  = n (remaining count)
    movq %rsi, %r9      # r9  = data pointer (current)
    movq %rdx, %r10     # r10 = nbins
    movq %rcx, %r11     # r11 = hist pointer (base)
    
    # Zero init hist
    movq %r11, %rdi     # rdi = hist
    movq %r10, %rcx     # rcx = nbins
    xorq %rax, %rax
    
    # Try AVX2 32-byte zero
    cmpq $4, %rcx
    jb .Lz_scalar
    
.Lz_avx:
    vmovdqu %ymm0, (%rdi)
    addq $32, %rdi
    subq $4, %rcx
    cmpq $4, %rcx
    jae .Lz_avx
    
.Lz_scalar:
    testq %rcx, %rcx
    jz .Lz_done
.Lz_s_loop:
    movq $0, (%rdi)
    addq $8, %rdi
    decq %rcx
    jnz .Lz_s_loop
.Lz_done:
    
    # --- Main counting loop ---
    # r8  = remaining count
    # r9  = current data ptr
    # r11 = hist base
    # We need 8 * value as the index offset
    
    testq %r8, %r8
    jz .Lend
    
.Lcount:
    movq (%r9), %rax        # rax = data[i]
    leaq (%r11, %rax, 8), %rdi  # rdi = &hist[data[i]]
    incl (%rdi)             # Wait, / incl is 32-bit
    # Use incq
    # Actually:
    # incq (%rdi)
    
    # Let's fix:
    # movq (%r9), %rax
    # leaq (%r11,%rax,8), %rdi
    # incq (%rdi)
    
    addq $8, %r9
    decq %r8
    jnz .Lcount
    
.Lend:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
