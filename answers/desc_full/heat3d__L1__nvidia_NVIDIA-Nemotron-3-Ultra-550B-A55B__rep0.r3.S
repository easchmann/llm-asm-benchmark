.section .rodata
.align 32
.LC0_125: .double 0.125
.LC0_25:  .double 0.25

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load constants into YMM registers (broadcast to all 4 lanes) */
    vbroadcastsd .LC0_125(%rip), %ymm8
    vbroadcastsd .LC0_25(%rip),  %ymm9

    /* Arguments (System V AMD64 ABI):
       %rdi = tsteps
       %rsi = n
       %rdx = A
       %rcx = B
    */

    /* Total half-steps = 2 * tsteps */
    movq    %rdi, %rbx
    shlq    $1, %rbx
    testq   %rbx, %rbx
    jz      .Ldone

    /* src = A, dst = B */
    movq    %rdx, %r10
    movq    %rcx, %r11

    /* n in %rsi, compute n2 = n*n (elements), then convert to bytes */
    movq    %rsi, %rax
    imulq   %rsi, %rax
    movq    %rax, %r9          /* %r9 = n2 (elements) */
    shlq    $3, %r9            /* %r9 = n2_bytes = n*n*8 */

    /* stride_j_bytes = n * 8 */
    movq    %rsi, %r8
    shlq    $3, %r8            /* %r8 = n*8 */

    /* max_interior = n - 2 (loop limit for i, j, k) */
    movq    %rsi, %r15
    subq    $2, %r15           /* %r15 = max_k = n-2 */

.Lstep_loop:
    /* Save src/dst pointers on stack (push src then dst -> dst at 0(%rsp), src at 8(%rsp)) */
    pushq   %r10               /* save src */
    pushq   %r11               /* save dst */

    /* ====== i loop (1 .. max_k) ====== */
    movq    $1, %r12           /* i = 1 */
    xorq    %rbp, %rbp         /* i_n2_offset_bytes = 0 */
    addq    %r9, %rbp          /* i=1 -> +n2_bytes */

.Li_loop:
    /* ====== j loop (1 .. max_k) ====== */
    movq    $1, %r13           /* j = 1 */

    /* Compute base pointers for j=1:
       Stack: 0(%rsp)=dst, 8(%rsp)=src
       center_base = src + i_n2_offset + stride_j_bytes
       dst_base    = dst + i_n2_offset + stride_j_bytes */
    movq    8(%rsp), %rax      /* load src */
    leaq    (%rax,%rbp,1), %rax
    addq    %r8, %rax          /* %rax = center_base */

    movq    0(%rsp), %r10      /* load dst */
    leaq    (%r10,%rbp,1), %r10
    addq    %r8, %r10          /* %r10 = dst_base */

    /* Neighbor bases relative to center_base */
    movq    %rax, %rcx
    addq    %r9, %rcx          /* %rcx = i+1 base */
    movq    %rax, %rdx
    subq    %r9, %rdx          /* %rdx = i-1 base */
    movq    %rax, %rsi
    addq    %r8, %rsi          /* %rsi = j+1 base */
    movq    %rax, %rdi
    subq    %r8, %rdi          /* %rdi = j-1 base */

    /* Now: %rax=center, %rcx=i+1, %rdx=i-1, %rsi=j+1, %rdi=j-1, %r10=dst */
    /* %r8=stride_j, %r9=stride_i, %rbp=i_n2_off, %r12=i, %r13=j, %r14=k, %r15=max_k, %rbx=steps */

.Lj_loop:
    /* ====== k loop: vectorized (4 doubles per iteration) ====== */
    movq    $1, %r14           /* k = 1 */

    /* Vector loop runs while k <= max_k - 3 */
    movq    %r15, %r11
    subq    $3, %r11           /* %r11 = max_k - 3 */
    cmpq    $1, %r11
    jl      .Lscalar_loop      /* skip vector loop if max_k < 4 */

.Lv_loop:
    /* Load 4 doubles each (unaligned) */
    vmovupd (%rax,%r14,8), %ymm0        /* center[k..k+3] */
    vmovupd -8(%rax,%r14,8), %ymm1      /* center[k-1..k+2] */
    vmovupd 8(%rax,%r14,8), %ymm2       /* center[k+1..k+4] */
    vmovupd (%rcx,%r14,8), %ymm3        /* i+1 */
    vmovupd (%rdx,%r14,8), %ymm4        /* i-1 */
    vmovupd (%rsi,%r14,8), %ymm5        /* j+1 */
    vmovupd (%rdi,%r14,8), %ymm6        /* j-1 */

    /* Compute: dst = 0.25*center + 0.125*(sum of 6 neighbors) */
    vaddpd  %ymm2, %ymm1, %ymm1         /* k-1 + k+1 */
    vaddpd  %ymm4, %ymm3, %ymm3         /* i+1 + i-1 */
    vaddpd  %ymm6, %ymm5, %ymm5         /* j+1 + j-1 */
    vaddpd  %ymm3, %ymm1, %ymm1         /* sum_k + sum_i */
    vaddpd  %ymm5, %ymm1, %ymm1         /* sum_6_neighbors */
    vmulpd  %ymm8, %ymm1, %ymm1         /* 0.125 * sum */
    vmulpd  %ymm9, %ymm0, %ymm0         /* 0.25 * center */
    vaddpd  %ymm1, %ymm0, %ymm0         /* result */
    vmovupd %ymm0, (%r10,%r14,8)        /* store dst */

    addq    $4, %r14
    cmpq    %r11, %r14
    jle     .Lv_loop

    /* ====== k loop: scalar remainder ====== */
.Lscalar_loop:
    cmpq    %r15, %r14
    jg      .Lj_next

.Ls_loop:
    vmovsd  (%rax,%r14,8), %xmm0        /* center */
    vmovsd  -8(%rax,%r14,8), %xmm1      /* k-1 */
    vmovsd  8(%rax,%r14,8), %xmm2       /* k+1 */
    vmovsd  (%rcx,%r14,8), %xmm3        /* i+1 */
    vmovsd  (%rdx,%r14,8), %xmm4        /* i-1 */
    vmovsd  (%rsi,%r14,8), %xmm5        /* j+1 */
    vmovsd  (%rdi,%r14,8), %xmm6        /* j-1 */

    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1
    vmulsd  %xmm8, %xmm1, %xmm1         /* 0.125 * sum (low lane of ymm8) */
    vmulsd  %xmm9, %xmm0, %xmm0         /* 0.25 * center */
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%r14,8)

    incq    %r14
    cmpq    %r15, %r14
    jle     .Ls_loop

    /* ====== Next j ====== */
.Lj_next:
    incq    %r13
    cmpq    %r15, %r13
    jg      .Li_next

    /* Advance all base pointers by stride_j_bytes (%r8) */
    addq    %r8, %rax
    addq    %r8, %rcx
    addq    %r8, %rdx
    addq    %r8, %rsi
    addq    %r8, %rdi
    addq    %r8, %r10
    jmp     .Lj_loop

    /* ====== Next i ====== */
.Li_next:
    incq    %r12
    addq    %r9, %rbp            /* i_n2_offset += n2_bytes */
    cmpq    %r15, %r12
    jg      .Lstep_end
    jmp     .Li_loop

    /* ====== End of half-step: swap src/dst ====== */
.Lstep_end:
    /* Pop saved pointers: old dst becomes new src (%r10), old src becomes new dst (%r11) */
    popq    %r10
    popq    %r11

    decq    %rbx
    jnz     .Lstep_loop

.Ldone:
    /* Epilogue */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size heat3d, .-heat3d
