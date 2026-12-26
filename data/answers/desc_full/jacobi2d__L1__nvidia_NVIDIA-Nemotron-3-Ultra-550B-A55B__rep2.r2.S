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
    movq    %rdx, %r9           // r9 = src_base (A)
    movq    %rcx, %r10          // r10 = dst_base (B)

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

    /* offset_i = stride (i=1) */
    movq    %r8, %r15           // r15 = offset_i

    /* Load constant 0.2 into ymm15 and xmm15 */
    vmovsd  .LC0(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15

    /* Outer loop over tsteps */
    testq   %rdi, %rdi
    jz      .Lend

.Ltstep_loop:
    /* Two passes per time step */
    movq    $2, %rbx            // rbx = pass counter (2)

.Lpass_loop:
    /* Reset row offset for each pass */
    movq    %r8, %r15           // offset_i = stride

    /* i loop: for each interior row */
.Li_loop:
    /* Compute row pointers */
    leaq    (%r9,%r15), %rcx            // rcx = row_src_base
    movq    %rcx, %rdx
    subq    %r8, %rdx                   // rdx = row_up_base
    leaq    (%rcx,%r8), %r11            // r11 = row_down_base
    leaq    (%r10,%r15), %rbp           // rbp = row_dst_base

    /* Vector loop over interior columns (4 at a time) */
    movq    %r12, %rax                  // rax = vec_counter
    movq    $8, %rsi                    // rsi = j_byte_offset (j=1)
    testq   %rax, %rax
    jz      .Lremainder_loop            // skip if vec_iterations == 0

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

    /* Store result */
    vmovupd %ymm0, (%rbp,%rsi)

    /* Next vector */
    addq    $32, %rsi                   // j_byte_offset += 4*8
    decq    %rax
    jnz     .Lvector_loop

    /* Remainder loop for remaining columns (1-3) */
.Lremainder_loop:
    movq    %r14, %rax                  // rax = rem_counter
    testq   %rax, %rax
    jz      .Li_next_row

    /* rsi already holds correct start offset:
       - if vec_iterations==0: rsi=8
       - else: rsi = 8 + 32*vec_iterations */

.Lrem_loop:
    /* Scalar loads using xmm registers */
    vmovsd  (%rcx,%rsi), %xmm0          // center
    vmovsd  -8(%rcx,%rsi), %xmm1        // left
    vmovsd  8(%rcx,%rsi), %xmm2         // right
    vmovsd  (%rdx,%rsi), %xmm3          // up
    vmovsd  (%r11,%rsi), %xmm4          // down

    /* Compute sum = center + left + right + up + down */
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0

    /* Multiply by 0.2 (xmm15 holds 0.2) */
    vmulsd  %xmm15, %xmm0, %xmm0

    /* Store result */
    vmovsd  %xmm0, (%rbp,%rsi)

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
