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
    subq    $32, %rsp

    # Args:
    # rdi=n, rsi=alpha, rdx=beta, rcx=A, r8=B, r9=tmp
    # stack: [rsp+8]=x, [rsp+16]=y  (after push of rbp, the original args shift)
    # Actually: original rsp before prologue. After push rbp, rsp-8.
    # After push rbx,r12,r13,r14,r15: rsp-8-40 = rsp-48 from original
    # subq $32, %rsp: now rsp-48-32 = rsp-80 from original
    # Original x was at orig_rsp + 8*6 = orig_rsp + 48
    # Original y was at orig_rsp + 8*7 = orig_rsp + 56
    # Current rsp = orig_rsp - 80
    # So x is at rsp + 80 + 48 = rsp + 128
    #    y is at rsp + 80 + 56 = rsp + 136

    movq    %rdi, %r12           # r12 = n
    movsd   128(%rsp), %xmm13    # alpha
    movsd   136(%rsp), %xmm14    # beta
    movq    %rcx, %r13           # A
    movq    %r8,  %r14           # B
    movq    %r9,  %r15           # tmp
    movq    128(%rsp), %r10      # x -- wait, r10 was pushed. Let me re-check.
    
    # r10 is NOT a callee-saved register! I only saved rbx,r12,r13,r14,r15.
    # r10 and r11 are caller-saved, so I can use them freely without saving.
    # But I need to load x and y from the stack.

    movq    128(%rsp), %r10      # x
    movq    136(%rsp), %r11      # y

    imulq   $8, %r12, %rbx       # rbx = n * 8 (row stride in bytes)

    movq    $0, %rax             # i = 0

.L_outer:
    # Compute row pointers for i
    imulq   %rbx, %rax, %rcx     # rcx = i * row_stride
    leaq    (%r13, %rcx), %r8    # r8 = A_row
    leaq    (%r14, %rcx), %rcx   # rcx = B_row
    movq    %r10, %r9            # r9 = x (current, will advance)

    xorpd   %xmm0, %xmm0         # acc_tmp = 0
    xorpd   %xmm1, %xmm1         # acc_y = 0

    # Save i before clobbering rax
    pushq   %rax

    # Vector loop: process 4 at a time
    movq    %r12, %rax
    andq    $-4, %rax, %rax      # rax = vec_count
    shrq    $2, %rax             # rax = vec_iters
    jz      .L_skip_vec

.L_vec_loop:
    vmovupd (%r8), %ymm2
    vmovupd (%rcx), %ymm3
    vmovupd (%r9), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm5
    vmulpd  %ymm3, %ymm4, %ymm6

    # Reduce ymm5
    vextractf128 $1, %ymm5, %xmm7
    vextractf128 $0, %ymm5, %xmm8
    vaddpd  %xmm8, %xmm7, %xmm9
    vshufpd $0x01, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm0, %xmm0

    # Reduce ymm6
    vextractf128 $1, %ymm6, %xmm7
    vextractf128 $0, %ymm6, %xmm8
    vaddpd  %xmm8, %xmm7, %xmm9
    vshufpd $0x01, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm1, %xmm1

    addq    $32, %r8
    addq    $32, %rcx
    addq    $32, %r9
    decq    %rax
    jnz     .L_vec_loop

.L_skip_vec:
    # Tail loop
    movq    %r12, %rax
    andq    $3, %rax
    jz      .L_skip_tail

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
    jnz     .L_tail_loop

.L_skip_tail:
    vzeroupper

    # Restore i
    popq    %rax

    # y[i] = alpha * acc_tmp + beta * acc_y
    imulq   $8, %rax, %rcx
    leaq    (%r11, %rcx), %rcx   # &y[i]

    movsd   %xmm0, %xmm2
    mulsd   %xmm13, %xmm2
    movsd   %xmm1, %xmm3
    mulsd   %xmm14, %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%rcx)

    incq    %rax
    cmpq    %r12, %rax
    jl      .L_outer

.L_done:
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
