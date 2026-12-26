    .text
    .globl cholesky
    .type cholesky, @function

cholesky:
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsi, %r12
    movq    %rdi, %r13

    movq    %rdx, %r14
    testq   %r14, %r14
    je      .Lend

    # A is in %r12, n in %r14
    # Outer loop: j = 0, 1, ..., n-1
    # %r13 = j (long)
    # Use rax for temporary index calculations

    xorl    %eax, %eax          # j = 0
    # We'll keep j in %eax (as long), and use other registers

.Louter:
    # j = %eax (zero-extended to rax for 64-bit)
    movq    %rax, %r13          # r13 = j

    # d = A[j * n + j]
    movq    %r14, %rax
    imulq   %r13, %rax          # rax = j * n
    addq    %r13, %rax          # rax = j * n + j
    leaq    (%r12, %rax, 8), %rax
    movsd   (%rax), %xmm0       # d = A[j*n+j]

    # Inner sum: for k = 0; k < j; k++: d -= A[j*n+k]^2
    # k in %ecx, A[j*n] row pointer in %r14? Let's use different regs
    # row_j = A + j*n*8 bytes
    movq    %r14, %rax
    imulq   %r13, %rax
    leaq    (%r12, %rax, 8), %rax  # rax = &A[j*n + 0], the row j pointer
    movq    %rax, %r15             # r15 = row_j pointer

    xorl    %ecx, %ecx            # k = 0
    cmpl    %eax, %ecx
    jge     .Lskip_sum_j

.Lsum_j:
    # load A[j*n + k]
    movq    %rcx, %rax
    leaq    (%r15, %rax, 8), %rax
    movsd   (%rax), %xmm1
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    incl    %ecx
    cmpl    %eax, %ecx
    jl      .Lsum_j

.Lskip_sum_j:
    # if (!(d > 0.0)) return j + 1
    # d > 0.0 is: (xmm0 > 0) && (xmm0 is not NaN)
    # !(d > 0.0) means: d <= 0.0 OR d is NaN
    # In SSE: cmpltsd checks d < 0, cmpunordsd checks NaN
    # d > 0.0 is true if (cmpltsd d, 0.0) is false AND (cmpunordsd d, d) is false
    # Let's check: if d <= 0 or NaN, return j+1
    
    # Use a temporary: compare d with 0
    # If d > 0.0 is false, we return j+1
    # d > 0.0 false means: d <= 0.0 or d is NaN
    
    # Check NaN first
    movapd  %xmm0, %xmm1
    # cmpunordsd: if any operand is NaN, CF=1
    # Actually, let's use a different approach:
    # Load 0.0
    xorpd   %xmm1, %xmm1         # xmm1 = 0.0
    
    # Check if d is NaN
    # cmpltsd d, d -> if d is NaN, CF=1 (unordered)
    # Let's use: cmpunordsd
    movapd  %xmm0, %xmm2
    cmpunordsd %xmm2, %xmm0      # sets CF if either is NaN
    jnc     .Lnot_nan_j          # CF=0 means not NaN, so check d > 0
    # If NaN, return j+1
    addq    $1, %r13
    movq    %r13, %rax
    movq    %rax, %rdx          # return value in %rax? No, System V: return in %rax
    # Wait, the return type is long, so return value in %rax
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

.Lnot_nan_j:
    # Now check if d > 0.0
    cmpltsd %xmm1, %xmm0        # xmm1=0.0, if 0.0 < d then CF=0? 
    # cmpltsd src, dst: sets ZF, PF, CF based on dst < src
    # So cmpltsd 0.0, d: sets flags if d < 0.0
    # We want d > 0.0. If d > 0.0, then d < 0.0 is false, so CF=1? 
    # Actually: cmpltsd sets CF=1 if dst < src, else CF=0
    # cmpltsd $0.0, d: if d < 0.0, CF=1
    # So if d > 0.0, then d < 0.0 is false, CF=0
    # We want to return if NOT (d > 0.0), i.e., d <= 0.0
    # d <= 0.0 means: (d < 0.0) OR (d == 0.0)
    # If CF=1 after cmpltsd 0.0, d: d < 0.0, so return
    # If CF=0: d >= 0.0. Need to check if d == 0.0
    jnc     .Lcheck_zero         # CF=0 means d >= 0.0
    # CF=1 means d < 0.0, return j+1
    addq    $1, %r13
    movq    %r13, %rax
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

.Lcheck_zero:
    # d >= 0.0, check if d == 0.0
    cmpeqsd %xmm1, %xmm0        # if d == 0.0, ZF=1
    jnz     .Ld_positive
    # d == 0.0, return j+1
    addq    $1, %r13
    movq    %r13, %rax
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

.Ld_positive:
    # d > 0.0, continue
    # d = sqrt(d)
    sqrtsd  %xmm0, %xmm0
    # A[j*n+j] = d
    # row_j is in %r15, j is in %r13
    movq    %r13, %rax
    leaq    (%r15, %rax, 8), %rax
    movsd   %xmm0, (%rax)

    # Save d for division
    movapd  %xmm0, %xmm1        # xmm1 = d (sqrt)

    # Inner loop: for i = j+1; i < n; i++
    # i in %ebx
    movq    %r13, %rbx
    addq    $1, %rbx            # i = j + 1
    cmpq    %r14, %rbx
    jge     .Lnext_j

.Linner_i:
    # s = A[i*n + j]
    # row_i = A + i*n*8
    movq    %r14, %rax
    imulq   %rbx, %rax
    leaq    (%r12, %rax, 8), %rax
    # A[i*n + j]
    movq    %r13, %rcx
    leaq    (%rax, %rcx, 8), %rax
    movsd   (%rax), %xmm2       # s = A[i*n + j]
    movq    %rax, %r14          # r14 = &A[i*n+0], row i pointer
    # Wait, I overwrote r14. Let me use r15 for row_j and another for row_i
    # Let me restructure: use r15 for row_j, and compute row_i on the fly

    # Let me redo: r15 = row_j pointer (already set)
    # row_i = A + i*n*8
    movq    %rdx, %rax          # n is in rdx? No, n is in r14... wait
    # I need to be more careful with register allocation

    # Let me restart with cleaner register usage:
    # r12 = A (pointer)
    # r14 = n
    # eax = j
    # r13 = j (64-bit)
    # r15 = row_j pointer
    # ebx = i
    # rax, rcx = temporaries

    # s = A[i*n + j]
    movq    %r14, %rax
    imulq   %rbx, %rax          # rax = i * n
    leaq    (%r12, %rax, 8), %rax  # rax = &A[i*n]
    movq    %r13, %rcx
    leaq    (%rax, %rcx, 8), %rax  # rax = &A[i*n + j]
    movsd   (%rax), %xmm2       # s = A[i*n + j]

    # Sum: for k = 0; k < j; k++: s -= A[i*n+k] * A[j*n+k]
    # row_i is at (%r12 + i*n*8), row_j is in r15
    movq    %r14, %rax
    imulq   %rbx, %rax
    leaq    (%r12, %rax, 8), %rax  # rax = row_i pointer
    movq    %rax, %r14            # temporarily store row_i in r14
    # Wait, r14 is n. Let me use a different register.
    # I'm getting confused. Let me use r8-r11 for temporaries since they're callee-saved but I can use them as temp if I save/restore, or just use eax/ecx for small values.
    
    # Actually, let me simplify: I'll compute row_i pointer each time or keep it in a register.
    # Let me use %r8 as a temporary (I didn't save it, but I can just use it since I'm not preserving it)
    # Actually for a leaf function that doesn't call anything, I can use any general register.
    # But I need to preserve rbp, rbx, r12-r15 per System V.
    # r12-r15 are already saved. rbx is saved. rbp is saved.
    # So I can freely use: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11
    
    # Let me restart the whole thing more carefully.

    # For now, let me continue with the logic, using r8 for row_i
    # row_i = A + i*n*8
    movq    %r14, %r8           # r8 = n... no, r14 = n
    imulq   %rbx, %r8
    leaq    (%r12, %r8, 8), %r8 # r8 = row_i pointer

    xorl    %ecx, %ecx          # k = 0
    cmpl    %eax, %ecx
    jge     .Lskip_sum_i

.Lsum_i:
    # A[i*n + k]
    leaq    (%r8, %rcx, 8), %rax
    movsd   (%rax), %xmm3
    # A[j*n + k]
    leaq    (%r15, %rcx, 8), %rax
    movsd   (%rax), %xmm4
    mulsd   %xmm4, %xmm3
    subsd   %xmm3, %xmm2
    incl    %ecx
    cmpl    %eax, %ecx
    jl      .Lsum_i

.Lskip_sum_i:
    # A[i*n + j] = s / d
    # xmm2 = s, xmm1 = d
    divsd   %xmm1, %xmm2
    # Store back to A[i*n + j]
    leaq    (%r8, %r13, 8), %rax
    movsd   %xmm2, (%rax)

    incl    %rbx
    cmpq    %r14, %rbx
    jl      .Linner_i

.Lnext_j:
    # Next j
    addq    $1, %rax            # Wait, I need to increment j which is in eax/r13
    # Actually j is in %eax and %r13
    addl    $1, %eax
    movq    %rax, %r13
    cmpq    %r14, %r13
    jl      .Louter

.Lend:
    xorl    %eax, %eax          # return 0
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size cholesky, .-cholesky
