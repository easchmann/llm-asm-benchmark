/* jacobi2d.S - AVX2 implementation of 2D Jacobi iteration */
.section .rodata
.align 32
.LC0:
    .double 0.2             // 0.2 constant for multiplication

.section .text
.globl jacobi2d
.type jacobi2d, @function
.align 16

jacobi2d:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B */
    movq    %rdx, %r9           // r9 = A_base
    movq    %rcx, %r10          // r10 = B_base

    /* Compute stride = n * 8 (bytes per row) */
    movq    %rsi, %r8
    salq    $3, %r8             // r8 = stride

    /* Compute vec_iterations = (n-2)/4, rem_count = (n-2)%4 */
    movq    %rsi, %rax
    subq    $2, %rax            // n-2
    xorq    %rdx, %rdx
    movq    $4, %rcx
    divq    %rcx                // rax = vec_iterations, rdx = rem_count
    movq    %rax, %r12          // r12 = vec_iterations
    movq    %rdx, %r14          // r14 = rem_count

    /* Compute limit_offset = (n-1)*stride */
    movq    %rsi, %rax
    decq    %rax                // n-1
    imulq   %r8, %rax
    movq    %rax, %r13          // r13 = limit_offset

    /* Compute rem_start_byte = (1 + vec_iterations*4) * 8 */
    leaq    1(,%r12,4), %rbp    // rbp = rem_start
    salq    $3, %rbp            // rbp = rem_start_byte

    /* Load constant 0.2 into ymm15 */
    vmovsd  .LC0(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15

    /* Outer loop over tsteps */
    testq   %rdi, %rdi
    jz      .Lend

.Ltstep_loop:
    /* Two passes per time step */
    movq    $2, %rbx            // rbx = pass counter (2)

.Lpass_loop:
    /* r9 = src_base, r10 = dst_base for this pass */
    /* Stencil pass: compute dst from src */
    /* Initialize offset_i = stride (i=1) */
    movq    %r8, %r15

    /* i loop: for each interior row */
.Li_loop:
    /* Compute row pointers */
    leaq    (%r9,%r15), %rcx            // rcx = row_src_base
    leaq    (%r9,%r15), %rdx            // rdx = row_src_base (copy)
    subq    %r8, %rdx                   // rdx = row_up_base
    leaq    (%r9,%r15), %r11            // r11 = row_src_base (copy)
    addq    %r8, %r11                   // r11 = row_down_base

    /* Vector loop over interior columns (4 at a time) */
    movq    %r12, %rax                  // rax = vec_counter
    testq   %rax, %rax
    jz      .Lremainder_loop            // skip if vec_iterations == 0
    movq    $8, %rsi                    // rsi = j_byte_offset (j=1)

.Lvector_loop:
    /* Load center, left, right, up, down */
    vmovupd (%rcx,%rsi), %ymm0          // center
    vmovupd -8(%rcx,%rsi), %ymm1        // left
    vmovupd 8(%rcx,%rsi), %ymm2         // right
    vmovupd (%rdx,%rsi), %ymm3          // up
    vmovupd (%r11,%rsi), %ymm4          // down

    /* Compute sum = center + left + right + up + down */
    vaddpd  %ymm1, %ymm0, %ymm0         // center + left
    vaddpd  %ymm2, %ymm0, %ymm0         // + right
    vaddpd  %ymm3, %ymm0, %ymm0         // + up
    vaddpd  %ymm4, %ymm0, %ymm0         // + down

    /* Multiply by 0.2 */
    vmulpd  %ymm15, %ymm0, %ymm0

    /* Compute row_dst_base in rdx (reuse rdx after up is loaded) */
    leaq    (%r10,%r15), %rdx           // rdx = row_dst_base

    /* Store result */
    vmovupd %ymm0, (%rdx,%rsi)

    /* Next vector */
    addq    $32, %rsi                   // j_byte_offset += 4*8
    decq    %rax
    jnz     .Lvector_loop

    /* Remainder loop for remaining columns (1-3) */
.Lremainder_loop:
    movq    %r14, %rax                  // rax = rem_counter
    testq   %rax, %rax
    jz      .Li_next_row

    movq    %rbp, %rsi                  // rsi = j_byte_offset = rem_start_byte
    leaq    (%r10,%r15), %rdx           // rdx = row_dst_base

.Lrem_loop:
    /* Scalar loads using xmm registers */
    vmovsd  (%rcx,%rsi), %xmm0          // center
    vmovsd  -8(%rcx,%rsi), %xmm1        // left
    vmovsd  8(%rcx,%rsi), %xmm2         // right

    /* up = row_up_base + j = (rcx - r8) + rsi */
    leaq    (%rcx,%rsi), %r11
    subq    %r8, %r11
    vmovsd  (%r11), %xmm3               // up

    /* down = row_down_base + j = (rcx + r8) + rsi */
    leaq    (%rcx,%rsi), %r11
    addq    %r8, %r11
    vmovsd  (%r11), %xmm4               // down

    /* Compute sum = center + left + right + up + down */
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0

    /* Multiply by 0.2 (xmm15 holds 0.2) */
    vmulsd  %xmm15, %xmm0, %xmm0

    /* Store result */
    vmovsd  %xmm0, (%rdx,%rsi)

    /* Next remainder column */
    addq    $8, %rsi
    decq    %rax
    jnz     .Lrem_loop

.Li_next_row:
    /* Next row */
    addq    %r8, %r15                   // offset_i += stride
    cmpq    %r13, %r15                  // compare with limit_offset
    jl      .Li_loop

    /* End of stencil pass: swap src and dst for next pass */
    xchgq   %r9, %r10
    decq    %rbx
    jnz     .Lpass_loop

    decq    %rdi
    jnz     .Ltstep_loop

.Lend:
    /* Clean up YMM state before returning */
    vzeroupper

    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size jacobi2d, .-jacobi2d
