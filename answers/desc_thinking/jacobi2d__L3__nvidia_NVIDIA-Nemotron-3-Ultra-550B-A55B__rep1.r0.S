.section .rodata
.align 8
.LC0:
    .double 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments (System V AMD64 ABI):
    #   rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq    %rsi, %rbx        # n
    movq    %rdi, %r12        # tsteps
    movq    %rdx, %r14        # A (base)
    movq    %rcx, %r15        # B (base)

    # stride = n * 8 (bytes per row)
    leaq    (,%rbx,8), %r13

    # full_chunks = (n-2) / 4
    movq    %rbx, %rax
    subq    $2, %rax
    movq    %rax, %rbp
    shrq    $2, %rbp          # rbp = full_chunks

    # Broadcast 0.2 to ymm5 (four copies)
    vbroadcastsd .LC0(%rip), %ymm5

    # Outer loop over tsteps
.Ltsteps_loop:
    # ========== Sweep 1: src = A, dst = B ==========
    movq    %r14, %r8         # src_row = A + stride
    addq    %r13, %r8
    movq    %r14, %r9         # src_row_up = A
    movq    %r14, %r10
    addq    %r13, %r10
    addq    %r13, %r10        # src_row_down = A + 2*stride
    movq    %r15, %r11
    addq    %r13, %r11        # dst_row = B + stride

    movq    $1, %rdx          # row index i = 1
    movq    %rbx, %rsi
    subq    $2, %rsi          # rsi = n-2 (last interior row)

.Lrow_loop_1:
    movq    $8, %rax          # column offset for j=1 (8 bytes)
    movq    %rbp, %rcx        # chunk counter
    testq   %rcx, %rcx
    jz      .Lremainder_1

.Lchunk_loop_1:
    vmovupd (%r8,%rax), %ymm0         # center
    vmovupd (%r9,%rax), %ymm1         # up
    vmovupd (%r10,%rax), %ymm2        # down
    vmovupd -8(%r8,%rax), %ymm3       # left
    vmovupd 8(%r8,%rax), %ymm4        # right
    vaddpd  %ymm1, %ymm0, %ymm6
    vaddpd  %ymm2, %ymm6, %ymm6
    vaddpd  %ymm3, %ymm6, %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vmulpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r11,%rax)
    addq    $32, %rax
    decq    %rcx
    jnz     .Lchunk_loop_1

.Lremainder_1:
    # rem = (n-2) % 4
    movq    %rbx, %rcx
    subq    $2, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .Lrow_done_1

.Lscalar_loop_1:
    vmovsd  (%r8,%rax), %xmm0         # center
    vmovsd  (%r9,%rax), %xmm1         # up
    vmovsd  (%r10,%rax), %xmm2        # down
    vmovsd  -8(%r8,%rax), %xmm3       # left
    vmovsd  8(%r8,%rax), %xmm4        # right
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0       # multiply by 0.2
    vmovsd  %xmm0, (%r11,%rax)
    addq    $8, %rax
    decq    %rcx
    jnz     .Lscalar_loop_1

.Lrow_done_1:
    addq    %r13, %r8
    addq    %r13, %r9
    addq    %r13, %r10
    addq    %r13, %r11
    incq    %rdx
    cmpq    %rsi, %rdx
    jle     .Lrow_loop_1

    # ========== Sweep 2: src = B, dst = A ==========
    movq    %r15, %r8         # src_row = B + stride
    addq    %r13, %r8
    movq    %r15, %r9         # src_row_up = B
    movq    %r15, %r10
    addq    %r13, %r10
    addq    %r13, %r10        # src_row_down = B + 2*stride
    movq    %r14, %r11
    addq    %r13, %r11        # dst_row = A + stride

    movq    $1, %rdx          # row index i = 1
    # rsi still holds n-2

.Lrow_loop_2:
    movq    $8, %rax
    movq    %rbp, %rcx
    testq   %rcx, %rcx
    jz      .Lremainder_2

.Lchunk_loop_2:
    vmovupd (%r8,%rax), %ymm0
    vmovupd (%r9,%rax), %ymm1
    vmovupd (%r10,%rax), %ymm2
    vmovupd -8(%r8,%rax), %ymm3
    vmovupd 8(%r8,%rax), %ymm4
    vaddpd  %ymm1, %ymm0, %ymm6
    vaddpd  %ymm2, %ymm6, %ymm6
    vaddpd  %ymm3, %ymm6, %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vmulpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r11,%rax)
    addq    $32, %rax
    decq    %rcx
    jnz     .Lchunk_loop_2

.Lremainder_2:
    movq    %rbx, %rcx
    subq    $2, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .Lrow_done_2

.Lscalar_loop_2:
    vmovsd  (%r8,%rax), %xmm0
    vmovsd  (%r9,%rax), %xmm1
    vmovsd  (%r10,%rax), %xmm2
    vmovsd  -8(%r8,%rax), %xmm3
    vmovsd  8(%r8,%rax), %xmm4
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rax)
    addq    $8, %rax
    decq    %rcx
    jnz     .Lscalar_loop_2

.Lrow_done_2:
    addq    %r13, %r8
    addq    %r13, %r9
    addq    %r13, %r10
    addq    %r13, %r11
    incq    %rdx
    cmpq    %rsi, %rdx
    jle     .Lrow_loop_2

    # Next tstep
    decq    %r12
    jnz     .Ltsteps_loop

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size jacobi2d, .-jacobi2d
