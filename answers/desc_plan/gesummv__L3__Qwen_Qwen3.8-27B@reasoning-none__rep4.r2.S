    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # Prologue
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp
    subq    $32, %rsp       # Align stack, space for locals (y_ptr)

    # Load arguments
    # rdi: n, rsi: alpha, rdx: beta, rcx: A, r8: B, r9: tmp
    # x is at [rsp_entry + 8], y is at [rsp_entry + 16]
    # rsp_entry = rbp + 48
    # x is at rbp + 56
    # y is at rbp + 64

    movq    56(%rbp), %r10    # x base
    movq    64(%rbp), %r11    # y base
    movq    %rdi, %r12        # n
    movq    %rcx, %r13        # A base
    movq    %r8, %r14         # B base
    movq    %r9, %r15         # tmp base

    # Calculate row stride in bytes
    # stride = n * 8
    leaq    (%r12, %r12, 7), %r8

    # Store y base in a local variable (since r11 will be used as y_ptr in Pass 2)
    # Actually, we can just keep y base in a local if needed, or just use r11 as y_ptr and 
    # not touch the base until we reset it. But we need to reset r11 to y base for each row in Pass 2.
    # Let's store y base in -8(%rbp) to be safe.
    movq    %r11, -8(%rbp)

    # --- Pass 1: tmp[i] = alpha * dot(A[i], x) ---
    # Registers:
    # r12: n
    # r13: A base (will be used as row pointer)
    # r15: tmp base (will be used as tmp pointer)
    # r10: x base
    # r11: (not used in this pass, or can be x_ptr)
    # r9:  A row pointer
    # rcx: inner loop counter
    # rbx: outer loop counter

    movq    %r12, %rbx        # outer loop count
    movq    %r13, %r9         # r9 = A row ptr (initially A base)

.pass1_outer:
    movq    %r10, %r11        # r11 = x_ptr (reset to x base for each row)
    vpxorq  %ymm0, %ymm0      # vec acc
    vpxorq  %xmm1, %xmm1      # scalar acc

    # Vector loop count: n & ~3
    movq    %r12, %rcx
    andq    $-4, %rcx

.pass1_vec:
    vmovupd %ymm2, (%r11)     # load x
    vmovupd %ymm3, (%r9)      # load A_row
    vmulpd  %ymm4, %ymm2, %ymm3
    vaddpd  %ymm0, %ymm0, %ymm4
    addq    $32, %r11
    addq    $32, %r9
    subq    $4, %rcx
    jne     .pass1_vec

    # Tail loop count: n & 3
    movq    %r12, %rcx
    andq    $3, %rcx

.pass1_tail:
    movsd   %xmm2, (%r11)
    movsd   %xmm3, (%r9)
    mulsd   %xmm2, %xmm3, %xmm4
    addsd   %xmm1, %xmm4, %xmm1
    addq    $8, %r11
    addq    $8, %r9
    subq    $1, %rcx
    jne     .pass1_tail

    # Horizontal sum of ymm0
    vextractf128 %xmm2, %ymm0, 1
    vaddpd   %xmm3, %xmm0, %xmm2
    vhaddpd  %xmm4, %xmm3, %xmm3
    movsd    %xmm5, %xmm4     # scalar result from vector part

    # Add scalar tail sum
    addsd    %xmm5, %xmm1, %xmm5

    # Scale by alpha
    mulsd    (%rsi), %xmm5

    # Store to tmp
    # r15 is tmp base (pointing to current element)
    movsd    %xmm5, (%r15)
    
    # Advance pointers for next outer iteration
    addq     %r8, %r9         # A_row += stride
    addq     $8, %r15         # tmp_ptr += 8
    
    subq     $1, %rbx
    jne      .pass1_outer

    # --- Pass 2: y[i] = tmp[i] + beta * dot(B[i], x) ---
    # Registers:
    # r12: n
    # r14: B base (will be used as row pointer)
    # r15: tmp base (reset to start)
    # r10: x base
    # r11: y pointer (reset to y base for each row? No, y pointer advances)
    #      Wait, in Pass 2, we need to store y[i]. 
    #      We can use r11 as y_ptr and advance it by 8 each outer iteration.
    #      But we need to reset r11 to y base? No, y pointer just advances.
    #      However, x_ptr needs to be reset to x base each row.
    #      Let's use r10 as x_ptr, but we need x base. 
    #      I'll store x base in a local or re-load from rbp? 
    #      Actually, r10 holds x base. I can load x base into r10 each row? 
    #      No, r10 is already x base. I need a separate register for x_ptr.
    #      I used r11 for x_ptr in Pass 1. In Pass 2, I need y_ptr.
    #      Let's use r11 for y_ptr and load x_ptr into r10? No, r10 is x base.
    #      I'll use r13? No, A base (not needed in Pass 2). 
    #      Let's reuse r13 for x_ptr in Pass 2.
    
    movq    %r12, %rbx        # outer loop count
    movq    %r14, %r9         # r9 = B row ptr (initially B base)
    movq    %r15, %r15        # r15 = tmp_ptr (reset to start)
    movq    -8(%rbp), %r11    # r11 = y_ptr (initially y base)

.pass2_outer:
    movq    %r10, %r13        # r13 = x_ptr (reset to x base for each row)
    vpxorq  %ymm0, %ymm0      # vec acc
    vpxorq  %xmm1, %xmm1      # scalar acc

    # Vector loop count: n & ~3
    movq    %r12, %rcx
    andq    $-4, %rcx

.pass2_vec:
    vmovupd %ymm2, (%r13)     # load x
    vmovupd %ymm3, (%r9)      # load B_row
    vmulpd  %ymm4, %ymm2, %ymm3
    vaddpd  %ymm0, %ymm0, %ymm4
    addq    $32, %r13
    addq    $32, %r9
    subq    $4, %rcx
    jne     .pass2_vec

    # Tail loop count: n & 3
    movq    %r12, %rcx
    andq    $3, %rcx

.pass2_tail:
    movsd   %xmm2, (%r13)
    movsd   %xmm3, (%r9)
    mulsd   %xmm2, %xmm3, %xmm4
    addsd   %xmm1, %xmm4, %xmm1
    addq    $8, %r13
    addq    $8, %r9
    subq    $1, %rcx
    jne     .pass2_tail

    # Horizontal sum of ymm0
    vextractf128 %xmm2, %ymm0, 1
    vaddpd   %xmm3, %xmm0, %xmm2
    vhaddpd  %xmm4, %xmm3, %xmm3
    movsd    %xmm5, %xmm4     # scalar result from vector part

    # Add scalar tail sum
    addsd    %xmm5, %xmm1, %xmm5

    # Scale by beta
    mulsd    (%rdx), %xmm5

    # Load tmp[i]
    movsd    %xmm6, (%r15)

    # Add
    addsd    %xmm6, %xmm5, %xmm5

    # Store to y
    movsd    %xmm5, (%r11)

    # Advance pointers for next outer iteration
    addq     %r8, %r9         # B_row += stride
    addq     $8, %r15         # tmp_ptr += 8
    addq     $8, %r11         # y_ptr += 8
    
    subq     $1, %rbx
    jne      .pass2_outer

    # Epilogue
    vzeroupper
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gesummv, .-gesummv
