.text
.globl gesummv
.type gesummv, @function

gesummv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    movq    %rdi, %r12           # r12 = n
    movsd   %rsi, %xmm13         # alpha
    movsd   %rdx, %xmm14         # beta
    movq    %rcx, %r13           # A
    movq    %r8,  %r14           # B
    movq    %r9,  %r15           # tmp

    movq    112(%rsp), %r10      # x
    movq    120(%rsp), %r11      # y

    imulq   $8, %r12, %rbx       # rbx = n_bytes

    # Outer loop
    movq    $0, %rax             # i = 0

.L_outer:
    # Setup inner
    movq    %r13, %r8            # A_cur
    movq    %r14, %rcx           # B_cur
    movq    %r10, %r9            # x_cur
    xorpd   %xmm0, %xmm0         # acc_tmp
    xorpd   %xmm1, %xmm1         # acc_y

    # Save rax (i)
    pushq   %rax

    # Inner loop
    # count = n (r12)
    # vec_count = n & ~3
    andq    $-4, %r12, %rax      # rax = vec_count
    # rax is now vec_count.
    # Loop while rax > 0
    # Process 4 elements per iter.

.L_vec_loop:
    # Load
    vmovupd (%r8), %ymm2
    vmovupd (%rcx), %ymm3
    vmovupd (%r9), %ymm4
    # Multiply
    vmulpd  %ymm2, %ymm4, %ymm5
    vmulpd  %ymm3, %ymm4, %ymm6
    # Reduce ymm5 to scalar
    vextractf128 $1, %ymm5, %xmm7
    vextractf128 $0, %ymm5, %xmm8
    vaddpd  %xmm7, %xmm8, %xmm9
    vshufpd $0x01, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm0, %xmm0
    # Reduce ymm6 to scalar
    vextractf128 $1, %ymm6, %xmm7
    vextractf128 $0, %ymm6, %xmm8
    vaddpd  %xmm7, %xmm8, %xmm9
    vshufpd $0x01, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm1, %xmm1
    # Advance
    addq    $32, %r8
    addq    $32, %rcx
    addq    $32, %r9
    subq    $4, %rax
    jg      .L_vec_loop

    # Tail loop
    # rem = n - vec_count
    # vec_count was in rax (but we decremented it to 0 or negative)
    # rem = n & 3
    andq    $3, %r12, %rax       # rax = rem
    # Loop while rax > 0
.L_tail_loop:
    movsd   (%r8), %xmm2
    movsd   (%rcx), %xmm3
    movsd   (%r9), %xmm4
    mulsd   %xmm4, %xmm2
    addsd   %xmm2, %xmm0
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm1
    addq    $8, %r8
    addq    $8, %rcx
    addq    $8, %r9
    decq    %rax
    jg      .L_tail_loop

    # Finish inner
    vzeroupper

    # Restore rax (i)
    popq    %rax

    # y[i] = alpha * acc_tmp + beta * acc_y
    # i is in rax
    # y[i] is at y + i*8
    # r11 = y
    # Compute offset: rax*8
    imulq   $8, %rax, %rcx       # rcx = offset
    leaq    (%r11, %rcx), %rcx   # rcx = &y[i]
    
    movsd   %xmm0, %xmm2
    mulsd   %xmm13, %xmm2        # alpha * tmp
    movsd   %xmm1, %xmm3
    mulsd   %xmm14, %xmm3        # beta * y
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%rcx)        # store

    # Next outer iteration
    # r13 += n_bytes
    # r14 += n_bytes
    addq    %rbx, %r13
    addq    %rbx, %r14
    
    # i++
    incq    %rax
    cmpq    %r12, %rax
    jl      .L_outer

.L_done:
    # Epilogue
    vzeroupper
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gesummv, .-gesummv
