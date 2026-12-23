/* 3D heat equation kernel with two arrays, AVX2 optimized */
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

    /* Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B */
    movq    %rdi, %r15            # tsteps
    movq    %rsi, %r14            # n
    movq    %rdx, %r13            # A (preserved)
    movq    %rcx, %r12            # B (preserved)

    /* Compute strides: plane_stride = n*n*8, row_stride = n*8 */
    movq    %r14, %rax
    imulq   %r14, %rax            # n*n
    shlq    $3, %rax              # *8
    movq    %rax, %r11            # plane_stride
    movq    %r14, %rax
    shlq    $3, %rax              # n*8
    movq    %rax, %r10            # row_stride

    /* r14 = n-2 (interior limit for i,j,k) */
    subq    $2, %r14

    /* Load constants into vector registers */
    vbroadcastsd  c_0_25(%rip), %ymm0     # 0.25
    vbroadcastsd  c_0_125(%rip), %ymm1    # 0.125
    vbroadcastsd  c_6(%rip), %ymm5        # 6.0

/* ===================== Outer tsteps loop ===================== */
.L_tsteps_loop:
    /* ---------- Pass 0: src = A, dst = B ---------- */
    movq    %r13, %r8                 # src_base = A
    movq    %r12, %r9                 # dst_base = B
    pushq   %r12                      # save B, A (will use r12,r13 as counters)
    pushq   %r13
    call    .L_do_pass                # not a real call, just jump to shared code
.L_after_pass0:
    popq    %r13
    popq    %r12

    /* ---------- Pass 1: src = B, dst = A ---------- */
    movq    %r12, %r8                 # src_base = B
    movq    %r13, %r9                 # dst_base = A
    pushq   %r12
    pushq   %r13
    call    .L_do_pass
.L_after_pass1:
    popq    %r13
    popq    %r12

    /* Next tstep */
    decq    %r15
    jnz     .L_tsteps_loop

/* ===================== Epilogue ===================== */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

/* ===================== Shared pass kernel ===================== */
/* Inputs:
 *   %r8 = src_base, %r9 = dst_base
 *   %r10 = row_stride, %r11 = plane_stride
 *   %r14 = n-2 (limit)
 *   %r12, %r13 free for loop counters
 *   %ymm0=0.25, %ymm1=0.125, %ymm5=6.0
 * Clobbers: %rax,%rcx,%rdx,%rsi,%rdi,%rbx,%rbp,%r8,%r12,%r13, ymm2-ymm4
 */
.p2align 4
.L_do_pass:
    /* Initialize row pointers for i=1, j=1 */
    movq    %r8, %rdi
    addq    %r10, %rdi                # %rdi = row_im1_j (front)
    movq    %r8, %rsi
    addq    %r11, %rsi                # %rsi = row_i_jm1 (up)
    movq    %rsi, %rdx
    addq    %r10, %rdx                # %rdx = row_i_j (center)
    movq    %rdx, %rcx
    addq    %r10, %rcx                # %rcx = row_i_jp1 (down)
    movq    %r8, %rbx
    addq    %r11, %rbx
    addq    %r11, %rbx                # %rbx = src_base + 2*plane_stride
    addq    %r10, %rbx                # %rbx = row_ip1_j (back)
    movq    %r9, %rax
    addq    %r11, %rax
    addq    %r10, %rax                # %rax = dst_row

    /* i loop counter in %r12 */
    movq    %r14, %r12                # i_counter = n-2
.L_i_loop:
    /* j loop counter in %r13 */
    movq    %r14, %r13                # j_counter = n-2
.L_j_loop:
    /* ----- k loop (vector + scalar) ----- */
    /* %r8 free after initialization, use for max_k_vec */
    movq    %r14, %r8                 # n-2
    subq    $3, %r8                   # max_k_vec = n-5
    movq    $1, %rbp                  # k_start = 1
    cmpq    %r8, %rbp
    jg      .L_after_vector           # skip vector loop if n-2 < 4

.p2align 4
.L_vector_loop:
    vmovupd (%rdx,%rbp,8), %ymm2              # center
    vmovupd -8(%rdx,%rbp,8), %ymm3            # left
    vmovupd 8(%rdx,%rbp,8), %ymm4             # right
    vaddpd  %ymm4, %ymm3, %ymm3               # left+right
    vmovupd (%rsi,%rbp,8), %ymm4              # up
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd (%rcx,%rbp,8), %ymm4              # down
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd (%rdi,%rbp,8), %ymm4              # front
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd (%rbx,%rbp,8), %ymm4              # back
    vaddpd  %ymm4, %ymm3, %ymm3               # sum_neighbors
    vmulpd  %ymm5, %ymm2, %ymm4               # 6*center
    vsubpd  %ymm4, %ymm3, %ymm3               # sum - 6*center
    vmulpd  %ymm1, %ymm3, %ymm3               # *0.125
    vaddpd  %ymm3, %ymm2, %ymm2               # result
    vmovupd %ymm2, (%rax,%rbp,8)              # store
    addq    $4, %rbp
    cmpq    %r8, %rbp
    jle     .L_vector_loop

.L_after_vector:
    /* Scalar remainder loop */
    cmpq    %r14, %rbp
    jg      .L_after_scalar

.p2align 4
.L_scalar_loop:
    movsd   (%rdx,%rbp,8), %xmm0              # center
    movsd   -8(%rdx,%rbp,8), %xmm1            # left
    movsd   8(%rdx,%rbp,8), %xmm2             # right
    addsd   %xmm2, %xmm1
    movsd   (%rsi,%rbp,8), %xmm2              # up
    addsd   %xmm2, %xmm1
    movsd   (%rcx,%rbp,8), %xmm2              # down
    addsd   %xmm2, %xmm1
    movsd   (%rdi,%rbp,8), %xmm2              # front
    addsd   %xmm2, %xmm1
    movsd   (%rbx,%rbp,8), %xmm2              # back
    addsd   %xmm2, %xmm1                      # sum_neighbors
    movsd   %xmm0, %xmm2
    mulsd   c_6(%rip), %xmm2                  # 6*center
    subsd   %xmm2, %xmm1
    mulsd   c_0_125(%rip), %xmm1              # *0.125
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rax,%rbp,8)
    incq    %rbp
    cmpq    %r14, %rbp
    jle     .L_scalar_loop

.L_after_scalar:
    /* Update row pointers for next j (add row_stride) */
    addq    %r10, %rdi
    addq    %r10, %rsi
    addq    %r10, %rdx
    addq    %r10, %rcx
    addq    %r10, %rbx
    addq    %r10, %rax
    decq    %r13
    jnz     .L_j_loop

    /* After j loop, pointers are at j=n-1; step back to j=n-2 */
    subq    %r10, %rdi
    subq    %r10, %rsi
    subq    %r10, %rdx
    subq    %r10, %rcx
    subq    %r10, %rbx
    subq    %r10, %rax

    /* Update for next i */
    movq    %rdx, %rdi                        # new front = old center
    movq    %rbx, %rsi
    subq    %r10, %rsi                        # new up = old back - row_stride
    movq    %rbx, %rdx                        # new center = old back
    leaq    (%rbx,%r10), %rcx                 # new down = old back + row_stride
    leaq    (%rbx,%r11), %rbx                 # new back = old back + plane_stride
    addq    %r11, %rax                        # new dst_row += plane_stride

    decq    %r12
    jnz     .L_i_loop

    ret

/* ===================== Constants ===================== */
.section .rodata
.p2align 4
c_0_25:   .double 0.25
c_0_125:  .double 0.125
c_6:      .double 6.0

.size heat3d, .-heat3d
