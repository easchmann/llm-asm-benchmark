.file "heat3d.S"
.text
.globl heat3d
.type heat3d, @function

heat3d:
    /* ==================== Prologue ==================== */
    push    %rbx                    /* callee-saved: stride_j */
    push    %rbp                    /* callee-saved: stride_i */
    push    %r12                    /* callee-saved: num_vec */
    push    %r13                    /* callee-saved: rem */
    push    %r14                    /* callee-saved: src base */
    push    %r15                    /* callee-saved: dst base */
    sub     $24, %rsp               /* stack slots: tsteps, max_i, max_j (8 bytes each) */

    /* ==================== Save arguments & compute invariants ==================== */
    mov     %rdi, (%rsp)            /* save tsteps */
    mov     %rsi, %r11              /* n */
    sub     $2, %r11                /* max_i = n-2 */
    mov     %r11, 8(%rsp)           /* save max_i */
    mov     %r11, %r10              /* max_j = n-2 */
    mov     %r10, 16(%rsp)          /* save max_j */

    /* strides in bytes */
    mov     %rsi, %rbx
    shl     $3, %rbx                /* stride_j = 8 * n */
    mov     %rsi, %rbp
    imul    %rsi, %rbp              /* n * n */
    shl     $3, %rbp                /* stride_i = 8 * n * n */

    /* num_vec = (n-2)/4, rem = (n-2)%4 */
    mov     %r11, %r12
    shr     $2, %r12                /* num_vec */
    mov     %r11, %r13
    and     $3, %r13                /* rem */

    /* broadcast constants: 0.25 -> ymm14, 0.125 -> ymm15 */
    movabs  $0x3fd0000000000000, %rax   /* 0.25 */
    movq    %rax, %xmm14
    vbroadcastsd  %xmm14, %ymm14
    movabs  $0x3fc0000000000000, %rax   /* 0.125 */
    movq    %rax, %xmm15
    vbroadcastsd  %xmm15, %ymm15

    /* src/dst pointers */
    mov     %rdx, %r14              /* A */
    mov     %rcx, %r15              /* B */

    /* ==================== Outer tsteps loop ==================== */
    cmpq    $0, (%rsp)
    je      .Lend
.Ltstep:
    /* ---------- Kernel 1: src=%r14 (A) -> dst=%r15 (B) ---------- */
    mov     8(%rsp), %r11           /* max_i */
    mov     16(%rsp), %r10          /* max_j (will be reloaded each i) */

    /* initial plane pointers for i=1, j=1, k=1 */
    lea     (%r14,%rbp,1), %r8      /* plane_src = src + stride_i */
    add     %rbx, %r8               /* + stride_j */
    add     $8, %r8                 /* + 8 (k=1) */

    lea     (%r15,%rbp,1), %r9      /* plane_dst = dst + stride_i */
    add     %rbx, %r9
    add     $8, %r9

.Li_loop1:
    mov     %r8, %rax               /* row_src_start = plane_src */
    mov     %r9, %rcx               /* row_dst_start = plane_dst */
    mov     16(%rsp), %r10          /* reload max_j */

.Lj_loop1:
    push    %rax                    /* save row_src_start */
    push    %rcx                    /* save row_dst_start */

    mov     %r12, %rdi              /* vector counter = num_vec */
    test    %rdi, %rdi
    jz      .Lscalar1

.Lvec_loop1:
    vmovupd (%rax), %ymm0           /* center */
    vmovupd -8(%rax), %ymm1         /* left (k-1) */
    vmovupd 8(%rax), %ymm2          /* right (k+1) */

    /* down (j+1) */
    vmovupd (%rax,%rbx), %ymm4
    /* up (j-1) */
    mov     %rax, %rdx
    sub     %rbx, %rdx
    vmovupd (%rdx), %ymm3

    /* back (i+1) */
    mov     %rax, %rdx
    add     %rbp, %rdx
    vmovupd (%rdx), %ymm6
    /* front (i-1) */
    mov     %rax, %rdx
    sub     %rbp, %rdx
    vmovupd (%rdx), %ymm5

    /* sum neighbors: left+right + up+down + front+back */
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1

    /* result = 0.25*center + 0.125*sum_neighbors */
    vmulpd  %ymm14, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)

    add     $32, %rax
    add     $32, %rcx
    dec     %rdi
    jnz     .Lvec_loop1

.Lscalar1:
    mov     %r13, %rsi              /* scalar counter = rem */
    test    %rsi, %rsi
    jz      .Lj_next1

.Lscalar_loop1:
    movsd   (%rax), %xmm0           /* center */
    movsd   -8(%rax), %xmm1         /* left */
    addsd   8(%rax), %xmm1          /* + right */

    /* up */
    mov     %rax, %rdx
    sub     %rbx, %rdx
    addsd   (%rdx), %xmm1
    /* down */
    mov     %rax, %rdx
    add     %rbx, %rdx
    addsd   (%rdx), %xmm1

    /* front */
    mov     %rax, %rdx
    sub     %rbp, %rdx
    addsd   (%rdx), %xmm1
    /* back */
    mov     %rax, %rdx
    add     %rbp, %rdx
    addsd   (%rdx), %xmm1

    mulsd   %xmm14, %xmm0           /* 0.25 * center */
    mulsd   %xmm15, %xmm1           /* 0.125 * sum */
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rcx)

    add     $8, %rax
    add     $8, %rcx
    dec     %rsi
    jnz     .Lscalar_loop1

.Lj_next1:
    pop     %rcx                    /* restore row_dst_start */
    pop     %rax                    /* restore row_src_start */
    add     %rbx, %rax              /* next row_src_start */
    add     %rbx, %rcx              /* next row_dst_start */
    dec     %r10
    jnz     .Lj_loop1

    add     %rbp, %r8               /* next plane_src */
    add     %rbp, %r9               /* next plane_dst */
    dec     %r11
    jnz     .Li_loop1

    /* swap src/dst for second kernel */
    xchg    %r14, %r15

    /* ---------- Kernel 2: src=%r14 (B) -> dst=%r15 (A) ---------- */
    mov     8(%rsp), %r11           /* max_i */
    mov     16(%rsp), %r10          /* max_j */

    lea     (%r14,%rbp,1), %r8
    add     %rbx, %r8
    add     $8, %r8

    lea     (%r15,%rbp,1), %r9
    add     %rbx, %r9
    add     $8, %r9

.Li_loop2:
    mov     %r8, %rax
    mov     %r9, %rcx
    mov     16(%rsp), %r10

.Lj_loop2:
    push    %rax
    push    %rcx

    mov     %r12, %rdi
    test    %rdi, %rdi
    jz      .Lscalar2

.Lvec_loop2:
    vmovupd (%rax), %ymm0
    vmovupd -8(%rax), %ymm1
    vmovupd 8(%rax), %ymm2

    /* down */
    vmovupd (%rax,%rbx), %ymm4
    /* up */
    mov     %rax, %rdx
    sub     %rbx, %rdx
    vmovupd (%rdx), %ymm3

    /* back */
    mov     %rax, %rdx
    add     %rbp, %rdx
    vmovupd (%rdx), %ymm6
    /* front */
    mov     %rax, %rdx
    sub     %rbp, %rdx
    vmovupd (%rdx), %ymm5

    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1

    vmulpd  %ymm14, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)

    add     $32, %rax
    add     $32, %rcx
    dec     %rdi
    jnz     .Lvec_loop2

.Lscalar2:
    mov     %r13, %rsi
    test    %rsi, %rsi
    jz      .Lj_next2

.Lscalar_loop2:
    movsd   (%rax), %xmm0
    movsd   -8(%rax), %xmm1
    addsd   8(%rax), %xmm1

    /* up */
    mov     %rax, %rdx
    sub     %rbx, %rdx
    addsd   (%rdx), %xmm1
    /* down */
    mov     %rax, %rdx
    add     %rbx, %rdx
    addsd   (%rdx), %xmm1

    /* front */
    mov     %rax, %rdx
    sub     %rbp, %rdx
    addsd   (%rdx), %xmm1
    /* back */
    mov     %rax, %rdx
    add     %rbp, %rdx
    addsd   (%rdx), %xmm1

    mulsd   %xmm14, %xmm0
    mulsd   %xmm15, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rcx)

    add     $8, %rax
    add     $8, %rcx
    dec     %rsi
    jnz     .Lscalar_loop2

.Lj_next2:
    pop     %rcx
    pop     %rax
    add     %rbx, %rax
    add     %rbx, %rcx
    dec     %r10
    jnz     .Lj_loop2

    add     %rbp, %r8
    add     %rbp, %r9
    dec     %r11
    jnz     .Li_loop2

    /* swap back for next tstep */
    xchg    %r14, %r15

    /* decrement tsteps and loop */
    decq    (%rsp)
    jnz     .Ltstep

.Lend:
    /* ==================== Epilogue ==================== */
    add     $24, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size heat3d, .-heat3d
