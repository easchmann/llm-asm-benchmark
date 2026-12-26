.section .rodata
.align 32
const_0_2:
    .double 0.2, 0.2, 0.2, 0.2

.section .text
.align 16
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers
    movq    %rdi, %r12        # tsteps
    movq    %rsi, %r13        # n
    movq    %rdx, %r14        # A
    movq    %rcx, %r15        # B

    # Precompute constants
    movq    %r13, %r10
    shlq    $3, %r10          # r10 = n * 8 (bytes per row)
    movq    %r13, %r11
    decq    %r11              # r11 = n - 1
    movq    %r13, %r8
    subq    $5, %r8           # r8 = n - 5 (signed, used for vector loop limit)

    # Load constant 0.2 into ymm0 (broadcast)
    vbroadcastsd const_0_2(%rip), %ymm0

    # ==================== Outer loop over tsteps ====================
.tstep_loop:
    testq   %r12, %r12
    jle     .tstep_done
    decq    %r12

    # ==================== Phase 1: Compute B from A ====================
    # Initialize pointers for i=1
    leaq    (%r14,%r10), %rdi         # base_i   = A + 1*n*8
    movq    %r14, %rsi                # base_im1 = A + 0*n*8
    leaq    (%r14,%r10,2), %rdx       # base_ip1 = A + 2*n*8
    leaq    (%r15,%r10), %rcx         # dest     = B + 1*n*8
    movq    $1, %rbx                  # i = 1

.i_loop_phase1:
    cmpq    %r11, %rbx                # if i >= n-1 (i > n-2) exit
    jge     .i_loop_phase1_end

    movq    $1, %rbp                  # j = 1

.j_loop_phase1:
    # Vector loop condition: j <= n-5 (signed comparison)
    cmpq    %r8, %rbp
    jg      .rem_loop_phase1          # if j > n-5, go to remainder

    # Load 5 vectors (unaligned)
    vmovupd -8(%rdi,%rbp,8), %ymm1    # left_i   = A[i][j-1 .. j+2]
    vmovupd   (%rdi,%rbp,8), %ymm2    # center_i = A[i][j   .. j+3]
    vmovupd  8(%rdi,%rbp,8), %ymm3    # right_i  = A[i][j+1 .. j+4]
    vmovupd   (%rsi,%rbp,8), %ymm4    # center_im1 = A[i-1][j .. j+3]
    vmovupd   (%rdx,%rbp,8), %ymm5    # center_ip1 = A[i+1][j .. j+3]

    # sum = center_i + left_i + right_i + center_im1 + center_ip1
    vaddpd  %ymm1, %ymm2, %ymm6
    vaddpd  %ymm3, %ymm6, %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6

    # multiply by 0.2
    vmulpd  %ymm0, %ymm6, %ymm6

    # store to B
    vmovupd %ymm6, (%rcx,%rbp,8)

    addq    $4, %rbp                  # j += 4
    jmp     .j_loop_phase1

.rem_loop_phase1:
    # Remainder loop for j (scalar)
    cmpq    %r11, %rbp                # if j >= n-1 exit
    jge     .i_loop_phase1_next

    vmovsd  -8(%rdi,%rbp,8), %xmm1    # left
    vmovsd    (%rdi,%rbp,8), %xmm2    # center
    vmovsd   8(%rdi,%rbp,8), %xmm3    # right
    vmovsd    (%rsi,%rbp,8), %xmm4    # center_im1
    vmovsd    (%rdx,%rbp,8), %xmm5    # center_ip1

    vaddsd  %xmm1, %xmm2, %xmm6
    vaddsd  %xmm3, %xmm6, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmulsd  %xmm0, %xmm6, %xmm6       # xmm0 holds 0.2 (low 64 bits of ymm0)
    vmovsd  %xmm6, (%rcx,%rbp,8)

    incq    %rbp
    jmp     .rem_loop_phase1

.i_loop_phase1_next:
    # Advance row pointers by one row (n*8 bytes)
    addq    %r10, %rdi
    addq    %r10, %rsi
    addq    %r10, %rdx
    addq    %r10, %rcx
    incq    %rbx
    jmp     .i_loop_phase1

.i_loop_phase1_end:

    # ==================== Phase 2: Compute A from B ====================
    # Initialize pointers for i=1 (swap A and B roles)
    leaq    (%r15,%r10), %rdi         # base_i   = B + 1*n*8
    movq    %r15, %rsi                # base_im1 = B + 0*n*8
    leaq    (%r15,%r10,2), %rdx       # base_ip1 = B + 2*n*8
    leaq    (%r14,%r10), %rcx         # dest     = A + 1*n*8
    movq    $1, %rbx                  # i = 1

.i_loop_phase2:
    cmpq    %r11, %rbx
    jge     .i_loop_phase2_end

    movq    $1, %rbp                  # j = 1

.j_loop_phase2:
    cmpq    %r8, %rbp
    jg      .rem_loop_phase2

    vmovupd -8(%rdi,%rbp,8), %ymm1
    vmovupd   (%rdi,%rbp,8), %ymm2
    vmovupd  8(%rdi,%rbp,8), %ymm3
    vmovupd   (%rsi,%rbp,8), %ymm4
    vmovupd   (%rdx,%rbp,8), %ymm5

    vaddpd  %ymm1, %ymm2, %ymm6
    vaddpd  %ymm3, %ymm6, %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmulpd  %ymm0, %ymm6, %ymm6
    vmovupd %ymm6, (%rcx,%rbp,8)

    addq    $4, %rbp
    jmp     .j_loop_phase2

.rem_loop_phase2:
    cmpq    %r11, %rbp
    jge     .i_loop_phase2_next

    vmovsd  -8(%rdi,%rbp,8), %xmm1
    vmovsd    (%rdi,%rbp,8), %xmm2
    vmovsd   8(%rdi,%rbp,8), %xmm3
    vmovsd    (%rsi,%rbp,8), %xmm4
    vmovsd    (%rdx,%rbp,8), %xmm5

    vaddsd  %xmm1, %xmm2, %xmm6
    vaddsd  %xmm3, %xmm6, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmulsd  %xmm0, %xmm6, %xmm6
    vmovsd  %xmm6, (%rcx,%rbp,8)

    incq    %rbp
    jmp     .rem_loop_phase2

.i_loop_phase2_next:
    addq    %r10, %rdi
    addq    %r10, %rsi
    addq    %r10, %rdx
    addq    %r10, %rcx
    incq    %rbx
    jmp     .i_loop_phase2

.i_loop_phase2_end:

    jmp     .tstep_loop

.tstep_done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size jacobi2d, .-jacobi2d
