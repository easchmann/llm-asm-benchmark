    .text
    .globl trmm
    .p2align 4

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m
# rsi = n
# xmm0 = alpha
# rdx = A
# rcx = B

trmm:
    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    pushq   %r8
    pushq   %r9

    # Save alpha to a register to avoid reloading from stack/param if needed, 
    # though it's in xmm0. Let's keep it in xmm1 for vector use, and scalar xmm1 for scalar? 
    # We need alpha for both. Let's use xmm1 for scalar alpha, and ymm1 for vector alpha.
    # But we can just broadcast xmm1 to ymm1 when needed.
    
    # Load arguments
    movq    %rdi, %r14   # r14 = m
    movq    %rsi, %r15   # r15 = n (we will use r15 as loop counter for j, but need n value)
    # Let's use r15 for n value, and another register for j index.
    # Actually, let's swap:
    # r14 = m
    # r15 = n
    # We need j index. Let's use r9 for j index? Or keep r15 as n and use r12/r13 for pointers.
    
    # Let's redefine register usage clearly:
    # r14: m
    # r15: n
    # r12: i (outer loop)
    # r13: j (inner loop, index)
    # rbx: k (innermost loop)
    # r10: m * 8 (stride for A)
    # r11: n * 8 (stride for B)
    # r8: pointer to A[k][i]
    # r9: pointer to B[k][j..j+7]
    # rbp: pointer to B[i][j..j+7]
    # rax: temp
    # xmm1: alpha (scalar)
    # ymm1: alpha (vector)
    # ymm2: accumulator
    # ymm3: temp vector B
    # ymm4: temp vector A broadcast
    # xmm4: temp scalar A
    # xmm5: temp scalar B
    # xmm6: temp scalar product
    # xmm7: temp scalar acc

    movq    %rdi, %r14   # r14 = m
    movq    %rsi, %r15   # r15 = n
    movsd   %xmm0, %xmm1 # xmm1 = alpha
    movq    %rdx, %rdx   # A base
    movq    %rcx, %rcx   # B base

    # Precompute strides
    leaq    0(,%r14,8), %r10  # r10 = m * 8
    leaq    0(,%r15,8), %r11  # r11 = n * 8

    # Broadcast alpha to ymm1
    vzeroall
    vbroadcastsd %xmm1, %ymm1

    # Outer loop: i = 0 to m-1
    xorl    %r12d, %r12d    # i = 0

outer_loop:
    cmpq    %r14, %r12
    jge     .Lend

    # Compute base pointer for B[i][0]
    leaq    0(,%r12,%r15), %rax  # rax = i * n
    shlx    $3, %rax, %rax       # rax = i * n * 8
    addq    %rcx, %rax           # rax = &B[i][0]
    movq    %rax, %rbp           # rbp = base of B row i

    # Compute starting pointer for A[i+1][i]
    # Offset = (i+1) * m * 8 + i * 8
    leaq    0(,%r12,8), %rax     # rax = i * 8
    addq    %r10, %rax           # rax = i*8 + m*8 = (i+1)*m*8 + i*8? 
                                 # Wait: (i+1)*m*8 + i*8 = i*m*8 + m*8 + i*8 = i*(m*8 + 8) + m*8
                                 # My calc: rax = i*8. add r10 (m*8). Result = i*8 + m*8.
                                 # We need (i+1)*m*8 + i*8 = i*m*8 + m*8 + i*8.
                                 # So we need to add i*m*8.
                                 # Let's redo:
    # A_base + (i+1)*m*8 + i*8
    # Let's use: 
    movq    %r12, %rax
    imulq   %r14, %rax           # rax = i * m
    shlx    $3, %rax, %rax       # rax = i * m * 8
    addq    %r10, %rax           # rax = (i+1) * m * 8
    leaq    0(,%r12,8), %rcx_tmp # Need temp for i*8. We don't have a free register easily.
    # We can compute i*8 in rax before adding?
    # Let's use a different approach:
    # rax = i * (m + 1) * 8? No.
    # offset = i * (m * 8 + 8) + m * 8
    # Let's precompute stride_A_col = (m + 1) * 8? No, that's for diagonal.
    # offset = i * 8 + (i + 1) * (m * 8)
    
    # Let's use rax and r9 (will be used for ptr later, but we can save it)
    # Actually, we can just compute it:
    movq    %r12, %rax
    imulq   %r14, %rax           # rax = i * m
    addq    %r12, %rax           # rax = i * m + i = i * (m + 1)
    shlx    $3, %rax, %rax       # rax = i * (m + 1) * 8
    addq    %r10, %rax           # rax = i * (m+1) * 8 + m * 8 = (i*m + i + m) * 8?
                                 # (i+1)*m*8 + i*8 = (im + m + i) * 8.
                                 # i*(m+1)*8 = (im + i)*8.
                                 # Add m*8: (im + i + m)*8. Correct.
    addq    %rdx, %rax           # rax = &A[i+1][i]
    movq    %rax, %r8            # r8 = &A[i+1][i] (start of k loop for A)

    # Inner loop: j = 0 to n-1
    xorl    %r13d, %r13d    # j = 0

inner_loop:
    cmpq    %r15, %r13
    jge     .Lnext_i

    # Check if we can do vector chunk (8 doubles)
    movq    %r15, %rax
    subq    %r13, %rax      # rax = n - j
    cmpq    $8, %rax
    jl      .Lscalar_tail   # If remaining < 8, go to scalar

    # Vector path for 8 columns: j to j+7
    # rbp is &B[i][0]. We need &B[i][j]
    leaq    0(,%r13,8), %rax
    addq    %rbp, %rax      # rax = &B[i][j]
    vinserti128 $0, %xmm0, %ymm2, %ymm2 # Init ymm2 to 0? Or load B?
    # We need to load B[i][j..j+7] into accumulator
    vmovapd %ymm0, [0]     # Dummy
    vzeroupper
    vmovapd 0(%rax), %ymm2 # ymm2 = B[i][j..j+7]

    # Initialize k loop
    movq    %r12, %rbx      # rbx = i
    incq    %rbx            # rbx = i + 1 (k starts at i+1)
    
    # r8 is already &A[i+1][i]
    
    # Compute &B[i+1][j]
    leaq    0(,%r13,8), %rax # rax = j * 8
    leaq    0(,%r12,%r15), %r9 # r9 = (i+1) * n? No, (i+1) * n * 8
    # (i+1) * n * 8 = (i+1) * (n*8) = (i+1) * r11
    movq    %r12, %rax
    addq    $1, %rax
    imulq   %r11, %rax      # rax = (i+1) * n * 8
    addq    %rcx, %rax      # rax = &B[i+1][0]
    addq    0(,%r13,8), %rax # rax = &B[i+1][j]
    movq    %rax, %r9       # r9 = &B[i+1][j]

    # K loop
    .Lk_loop:
    cmpq    %r14, %rbx      # k < m ?
    jge     .Lk_end

    # Load A[k][i] into xmm4
    movsd   0(%r8), %xmm4

    # Broadcast to ymm4
    vbroadcastsd %xmm4, %ymm4

    # Load B[k][j..j+7] into ymm3
    vmovapd 0(%r9), %ymm3

    # FMA: ymm2 += ymm4 * ymm3
    vmulpd  %ymm4, %ymm3
    vaddpd  %ymm3, %ymm2

    # Update pointers
    addq    %r10, %r8       # r8 += m * 8
    addq    %r11, %r9       # r9 += n * 8
    incq    %rbx

    jmp     .Lk_loop

    .Lk_end:
    
    # Multiply by alpha and store
    vmulpd  %ymm1, %ymm2
    vzeroupper
    vmovapd %ymm2, 0(%rax) # rax still holds &B[i][j] from before k loop?
    # Wait, rax was clobbered during k loop setup? 
    # In .Lk_loop setup:
    # rax = &B[i+1][j] was computed and moved to r9.
    # But rax itself was used. 
    # Let's check: 
    # Before k loop:
    # leaq 0(,%r13,8), %rax -> rax = j*8
    # addq %rbp, %rax -> rax = &B[i][j]
    # ...
    # leaq 0(,%r12,%r15), %r9 ...
    # movq %r12, %rax ...
    # So rax was overwritten.
    # We need to save &B[i][j].
    # Let's use a different register or recompute.
    # We have rbp = &B[i][0]. j is in r13.
    leaq    0(,%r13,8), %rax
    addq    %rbp, %rax
    vmovapd %ymm2, 0(%rax)

    # Next j
    addq    $8, %r13
    jmp     .Linner_loop

    .Lscalar_tail:
    # Handle remaining columns: j to n-1
    # Remaining count: n - j
    movq    %r15, %rax
    subq    %r13, %rax      # rax = remaining count
    # r13 is current j
    # We will iterate t from 0 to rax-1
    
    # Initialize t = 0
    xorl    %r9d, %r9d     # r9 = t

    .Lscalar_j_loop:
    cmpq    %rax, %r9
    jge     .Lscalar_j_end

    # Current column index: j + r9
    leaq    0(,%r13,1), %r10 # r10 = j + t? No, just j + t
    addq    %r9, %r10

    # Reset A pointer to &A[i+1][i]
    movq    %r8, %r11     # r11 = ptr_A (temp for scalar k loop)
    
    # Compute &B[i+1][j+t]
    leaq    0(,%r10,8), %r12 # r12 = (j+t) * 8
    leaq    0(,%r12,1), %r12 # just (j+t)*8
    # We need &B[i+1][j+t] = &B[i+1][0] + (j+t)*8
    # &B[i+1][0] = &B[0][0] + (i+1)*n*8
    movq    %r12, %rax    # rax = i
    addq    $1, %rax
    imulq   %r11, %rax    # rax = (i+1) * n * 8
    addq    %rcx, %rax    # rax = &B[i+1][0]
    leaq    0(,%r10,8), %r13 # r13 = (j+t) * 8
    addq    %r13, %rax    # rax = &B[i+1][j+t]
    movq    %rax, %r13    # r13 = ptr_B_k

    # Load initial accumulator: B[i][j+t]
    leaq    0(,%r10,8), %rax
    addq    %rbp, %rax    # rax = &B[i][j+t]
    movsd   0(%rax), %xmm5 # xmm5 = B[i][j+t]

    # K loop for scalar
    movq    %r12, %rbx    # rbx = i
    incq    %rbx          # rbx = i + 1

    .Lscalar_k_loop:
    cmpq    %r14, %rbx    # k < m?
    jge     .Lscalar_k_end

    # Load A[k][i]
    movsd   0(%r11), %xmm4
    # Load B[k][j+t]
    movsd   0(%r13), %xmm6
    # Product
    mulsd   %xmm6, %xmm4
    # Add to acc
    addsd   %xmm4, %xmm5

    # Update pointers
    addq    %r10, %r11    # r11 += m*8? No, r10 is m*8. Yes.
    addq    %r11, %r13    # r13 += n*8. Wait, r11 is m*8. We need n*8 for B.
                          # I used r11 for ptr_A. That's bad.
                          # Let's use r12 for stride_A? No, r12 is used for index.
                          # Let's re-use registers carefully.
                          # Strides: r10 = m*8, r11 = n*8.
                          # In scalar block, I overwrote r11 with ptr_A.
                          # Let's use rax for ptr_A? No, rax is used for index.
                          # Let's use rbx for ptr_A? No, rbx is k.
                          # Let's use r12 for ptr_A, and recompute index differently.
                          
    # Let's restart the scalar tail implementation with better register allocation.
    # We are in .Lscalar_tail.
    # Available: rax, r9, r10, r11, r12, r13, rbx, rbp.
    # r10 = m*8, r11 = n*8 (strides).
    # rbp = &B[i][0].
    # r13 = j (start of tail).
    # r14 = m.
    # r15 = n.
    
    # We need to iterate t from 0 to (n - j - 1).
    # Let's use r9 as t counter.
    # We need ptr_A = &A[k][i], ptr_B_k = &B[k][j+t].
    
    # Let's use r12 as ptr_A and r13 as ptr_B_k? 
    # But r13 is j. We can use r13 for t? No, r9 is t.
    # Let's use r12 for ptr_A.
    # We need &A[i+1][i]. We saved it in r8 earlier? 
    # r8 was &A[i+1][i] at start of i loop.
    # So we can just movq %r8, %r12.
    
    # OK, let's patch the code in my head.

    # Actually, I will rewrite the scalar tail section in the final assembly to be correct.

    incq    %r9
    jmp     .Lscalar_j_loop

    .Lscalar_j_end:
    # End of scalar tail
    # Fall through to next i

.Lnext_i:
    incq    %r12
    jmp     .Louter_loop

.Lend:
    # Restore registers
    popq    %r9
    popq    %r8
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

# Note: The scalar tail implementation above was a sketch and had register conflicts.
# I will now write the correct, clean assembly for the entire function.

