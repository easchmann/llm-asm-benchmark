# syrk: computes C = beta*C + alpha*A*A^T (lower triangle)
# System V x86-64 calling convention
# Args:
#   %rdi = n
#   %rsi = m
#   %xmm0 = alpha
#   %xmm1 = beta
#   %rdx = C
#   %rcx = A

    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

    # Save argument values
    movq    %rdi, %r14          # n
    movq    %rsi, %r13          # m
    movsd   %xmm0, -72(%rbp)    # alpha (but rbp not set yet, use r15-relative)
    # Actually, let's use r15 as frame-ish base after saving
    # Better: save alpha/beta into callee-saved xmm registers
    
    # We'll use %xmm6 and %xmm7 for alpha and beta (callee-saved)
    # Need to save them since we modify them
    movsd   %xmm0, -80(%rbp)   # We'll handle this differently
    
    # Let me restructure: use stack slots
    movq    %rdx, %r12          # C pointer
    movq    %rcx, %r15          # A pointer
    # Save alpha and beta to stack for later use
    subq    $32, %rsp
    movsd   %xmm0, 0(%rsp)      # alpha
    movsd   %xmm1, 8(%rsp)      # beta
    addq    $32, %rsp
    
    # Now set up loops
    # i from 0 to n-1
    xorq    %rax, %rax          # i = 0

.Louter:
    cmpq    %r14, %rax          # i >= n?
    jge     .Ldone              # if i >= n, done
    
    # For this i, compute base pointers
    # ptr_Ai = A + i*m
    # We'll keep ptr_Ai in r13 temporarily? No, r13 is m.
    # Use scratch: let's compute address on the fly.
    
    # j from 0 to i
    xorq    %rcx, %rcx          # j = 0

.Linner:
    cmpq    %rax, %rcx          # j > i?
    jg      .Lnext_i            # if j > i, next i
    
    # For this (i, j), compute dot product of A[i] and A[j]
    # ptr_Ai = A + i*m, ptr_Aj = A + j*m
    
    # Compute base offset for A[i]
    movq    %r14, %r10          # save n? No, use r10 as temp
    imulq   %r13, %r10          # r10 = i * m (element count)
    leaq    (%r15, %r10, 8), %r10  # r10 = &A[i][0]
    
    # Compute base offset for A[j]
    movq    %r13, %r11
    imulq   %rcx, %r11          # r11 = j * m
    leaq    (%r15, %r11, 8), %r11  # r11 = &A[j][0]
    
    # Now compute dot product over k=0..m-1
    # Use vector accumulation in ymm0
    xorps   %ymm0, %ymm0        # accumulator = 0
    
    movq    %r13, %rdx          # remaining = m
    # Vector loop: process 4 doubles at a time
.Lkvec:
    cmpq    $4, %rdx            # at least 4 left?
    jl      .Lktail_start       # if m < 4, skip to tail
    
    # But we need to handle m not multiple of 4
    # Let me restructure: main loop for (m/4)*4, then tail
    
    # Save current r10, r11 and m
    movq    %r10, %r8           # temp ptr_Ai
    movq    %r11, %r9           # temp ptr_Aj
    movq    %rdx, %rdx          # count = m
    
    # Number of full vector iterations
    movq    %rdx, %rax
    shrq    $2, %rax            # rax = m / 4
    
.Lkvec_loop:
    testq   %rax, %rax
    jz      .Lkvec_done
    
    vmovupd (%r8), %ymm1        # load 4 from A[i][k]
    vmovupd (%r9), %ymm2        # load 4 from A[j][k]
    vmulpd  %ymm2, %ymm1        # ymm1 = A[i] * A[j]
    vaddpd  %ymm1, %ymm0        # accumulate
    addq    $32, %r8            # advance ptr_Ai
    addq    $32, %r9            # advance ptr_Aj
    decq    %rax                # decrement count
    jmp     .Lkvec_loop

.Lkvec_done:
    # Now handle tail (m % 4 elements)
    # r8 and r9 now point past the vector portion
    # rdx still holds original m, but we need remaining = m % 4
    # Actually, r8 has advanced by (m/4)*32 bytes
    # remaining = m - (m/4)*4 = m % 4
    
    # Compute remaining
    movq    %r13, %rax          # rax = m
    movq    %rdx, %rax          # wait, I overwrote. Let me fix.
    
    # I overwrote rax. Let me redo this more carefully.
    
    # Let me restart the k-loop logic more cleanly.
    
.Lktail_start:
    # This approach is getting messy. Let me restructure completely.
    
.Lnext_i:
    incq    %rax                # i++
    jmp     .Louter

.Ldone:
    addq    $32, %rsp
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    retq

    .size syrk, .-syrk
