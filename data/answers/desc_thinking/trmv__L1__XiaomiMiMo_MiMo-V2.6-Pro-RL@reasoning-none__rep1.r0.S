# GNU as, AT&T syntax, x86-64 Linux
.section .text
.globl trmv
.type trmv, @function
.p2align 4

trmv:
    # Arguments:
    #   rdi = n (long)
    #   rsi = L (const double *)
    #   rdx = x (const double *)
    #   rcx = y (double *)
    
    # Ymm registers are re-utilized for each row i: 
    # y mm 4 : Accumulator for the dot product of row i.
    
    xor     %r8, %r8            # i = 0
    
.p2align 4
.Lloop_i:
    # Loop over i from 0 to n-1
    cmp     %rdi, %r8
    jge     .Lend
    
    # Compute row offset: i * n
    mov     %r8, %rax
    imul    %rdi, %rax
    lea     (%rsi, %rax, 8), %r10   # r10 = &L[i][0]
    
    # Vector accumulator for row i, initialized to 0.0
    vpxor   ymm4, ymm4, ymm4
    vpxor   xmm4, xmm4, xmm4 # Ensure precision on low lane
    
    # Inner loop over j from 0 to i
    xor     %r9, %r9            # j = 0
    
    cmp     %r8, %r9
    jge     .Lhoriz_sum
    
.p2align 4
.Linner_loop:
    # Inner loop over j from 0 to i
    # Check if we can do 4 SIMD elements
    mov     %r8, %rax
    sub     %r9, %rax           # rax = i - j
    cmp     $4, %rax
    jl      .Ltail_loop
    
    # SIMD Block
    vmovupd (%r10, %r9, 8), %ymm5  # ymm5 = L_row[j:j+3]
    vfmadd231pd (%rdx, %r9, 8), %ymm5, %ymm4 # ymm4 += ymm5 * x[j:j+3]
    
    add     $4, %r9            # j += 4
    jmp     .Linner_loop

.p2align 4
.Ltail_loop:
    # Tail loop for j (j to i)
    cmp     %r8, %r9
    jge     .Lhoriz_sum
    
    # Scalar FMA for tail
    vmovsd  (%r10, %r9, 8), %xmm5
    vfmadd231sd (%rdx, %r9, 8), %xmm5, %xmm4 # ymm4_low += L[j] * x[j]
    
    inc     %r9
    jmp     .Ltail_loop
    
.p2align 4
.Lhoriz_sum:
    # Compute sum of ymm4 lanes and store y[i]
    
    # Sum lanes 2,3 into 0,1
    vextractf128 $0x01, %ymm1, %xmm5
    vaddpd  %xmm4, %xmm5, %xmm4      # xmm4 = lane0 + lane2, lane1 + lane3
    
    # Sum lanes 1 into 0
    vunpckhpd %xmm4, %xmm4, %xmm5 # xmm5 = lane1, lane1
    vaddsd  %xmm5, %xmm4, %xmm4      # xmm4 = (lane0 + lane2) + (lane1 + lane3)
    
    # Store result to y[i]
    vmovsd  %xmm4, (%rcx, %r8, 8)
    
    inc     %r8
    jmp     .Lloop_i
    
.Lend:
    vzeroupper
    ret
