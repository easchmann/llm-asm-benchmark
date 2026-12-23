.globl gesummv
.text

gesummv:
    # rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    # xmm0 = alpha, xmm1 = beta
    
    # Compute number of vector iterations: n & -4
    movq %rdi, %rax
    andq $-4, %rax     # rax = n rounded down to multiple of 4
    
    # Compute row stride in bytes: 8 * n
    leaq (, %rdi, 8), %r11  # r11 = 8*n
    
    # Initialize row index
    xorq %r10, %r10    # i = 0
    
.Lrow_loop:
    cmp %rdi, %r10
    jge .Ldone
    
    # Clear accumulators
    vxorpd %ymm2, %ymm2, %ymm2   # A-accumulator
    vxorpd %ymm3, %ymm3, %ymm3   # B-accumulator
    
    # Set up vector loop - use r12 for j (now a caller-saved reg)
    # Actually we must use only caller-saved in System V: rdi, rsi, rdx, rcx, r8, r9, r10, r11
    # But rdi, rsi, rdx, rcx, r8, r9 hold arguments, so use r10 for i and r11 for j
    # Reorder: keep n in rdi (still needed), stride in rax? No, keep stride in r11 is fine for i loop.
    # But we need a register for j. Let's use r12 if we save it, or repurpose.
    # Simpler: use r10 for j (column) and keep a separate row counter in a different reg.
    # Actually r10 is already used as row index. Let me restructure.
    
    # I'll use r10 as row index, and reuse r11 as column index temporarily but save stride elsewhere.
    # Save stride in rdx? No, rdx is B pointer. Let's store it on stack - but that's fine as we control it.
    # Better: use push/pop to preserve r12 if needed, but let's avoid extra stack usage.
    # We can use %rcx (tmp) as stride holder since we don't need it until the end.
    # Actually, let's do:
    
    # New plan: rsi=A, rdx=B, rcx=tmp, r8=x, r9=y, rdi=n
    # Stride: r10 can be used as j, and use r11 as row counter.
    # But we need n for comparisons. Keep n in rdi.
    # Row pointer advancement uses stride. Let's store stride in r11 (caller-saved).
    
    # Use r10 for j, r11 for stride, and use a stack variable for i? No.
    # Simplest fix: use r12 but save/restore it.
    
    # I'll just push r12, use it as j, and pop at the end.
    pushq %r12
    
    xorq %r10, %r10    # i = 0
    
.Lrow_loop:
    cmp %rdi, %r10
    jge .Ldone_restore
    
    # Clear accumulators
    vxorpd %ymm2, %ymm2, %ymm2   # A-accumulator
    vxorpd %ymm3, %ymm3, %ymm3   # B-accumulator
    
    # Set up vector loop
    xorq %r12, %r12    # j = 0
    
    cmpq %rax, %r12
    jge .Lscalar_part
    
.Lvector_loop:
    # Load x[j..j+3]
    vmovupd (%r8, %r12, 8), %ymm4
    # ymm4 = x[j], x[j+1], x[j+2], x[j+3]
    
    # A row: A[i*n + j..j+3]
    vmovupd (%rsi, %r12, 8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2
    
    # B row: B[i*n + j..j+3]
    vmovupd (%rdx, %r12, 8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm3, %ymm3
    
    addq $4, %r12
    cmpq %rax, %r12
    jl .Lvector_loop
    
.Lscalar_part:
    # Reduce ymm2 (A-acc) and ymm3 (B-acc) to scalars
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2   # xmm2[0] = sum of A row
    
    vextractf128 $1, %ymm3, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3   # xmm3[0] = sum of B row
    
    # Scalar remainder loop
    cmpq %rdi, %r12
    jge .Lstore
    
.Lscalar_loop:
    # A[i*n + j]
    movsd (%rsi, %r12, 8), %xmm4
    movsd (%r8, %r12, 8), %xmm5
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm2
    
    # B[i*n + j]
    movsd (%rdx, %r12, 8), %xmm5
    movsd (%r8, %r12, 8), %xmm6
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm3
    
    incq %r12
    cmpq %rdi, %r12
    jl .Lscalar_loop
    
.Lstore:
    # tmp[i] = A-sum
    movq %rcx, %rax
    leaq (%rax, %r10, 8), %rax
    movsd %xmm2, (%rax)
    
    # y[i] = alpha * A-sum + beta * B-sum
    movsd %xmm2, %xmm4
    mulsd %xmm0, %xmm4   # alpha * A-sum
    movsd %xmm3, %xmm5
    mulsd %xmm1, %xmm5   # beta * B-sum
    addsd %xmm5, %xmm4
    leaq (%r9, %r10, 8), %rax
    movsd %xmm4, (%rax)
    
    # Advance row pointers by 8*n
    addq %r11, %rsi
    addq %r11, %rdx
    
    # Next row
    incq %r10
    jmp .Lrow_loop
    
.Ldone_restore:
    popq %r12
.Ldone:
    vzeroupper
    ret
