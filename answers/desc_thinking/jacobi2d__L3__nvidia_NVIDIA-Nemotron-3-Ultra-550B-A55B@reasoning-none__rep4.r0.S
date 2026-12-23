#include <immintrin.h>

.text
.global jacobi2d
.type jacobi2d, @function
.align 32

jacobi2d:
    # RDI = tsteps, RSI = n, RDX = A, RCX = B
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15        # tsteps
    movq    %rsi, %r14        # n
    movq    %rdx, %r12        # A
    movq    %rcx, %r13        # B

    # Precompute constants
    vmovsd  .LC0(%rip), %xmm0         # 0.2
    vbroadcastsd %xmm0, %ymm0         # ymm0 = [0.2, 0.2, 0.2, 0.2]

    movq    %r14, %rax
    imulq   $8, %rax                  # row_stride = n * 8
    movq    %rax, %r8                 # r8 = row_stride
    leaq    (%rax,%rax), %r9          # r9 = 2 * row_stride

    # Loop over tsteps
    testq   %r15, %r15
    jle     .L_end_tsteps

.L_tsteps_loop:
    # ------------------------------------------------------------
    # Phase 1: A -> B
    # ------------------------------------------------------------
    movq    %r12, %rdi        # src = A
    movq    %r13, %rsi        # dst = B
    call    .L_update_kernel

    # ------------------------------------------------------------
    # Phase 2: B -> A
    # ------------------------------------------------------------
    movq    %r13, %rdi        # src = B
    movq    %r12, %rsi        # dst = A
    call    .L_update_kernel

    decq    %r15
    jne     .L_tsteps_loop

.L_end_tsteps:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# ============================================================
# Kernel: update interior of dst from src
# Arguments:
#   RDI = src (double*)
#   RSI = dst (double*)
#   R8  = row_stride (bytes)
#   R9  = 2*row_stride
#   R14 = n
#   YMM0 = 0.2
# Clobbers: RAX, RBX, RCX, RDX, R10, R11, YMM1-YMM5
# ============================================================
.L_update_kernel:
    pushq   %rbp
    movq    %rsp, %rbp

    movq    %rdi, %r10        # src base
    movq    %rsi, %r11        # dst base
    movq    %r14, %rax
    subq    $2, %rax          # n-2
    testq   %rax, %rax
    jle     .L_kernel_done    # n < 3, nothing to do

    # Row loop: i = 1 .. n-2
    xorl    %ebx, %ebx        # i = 0 (we will increment at start)
    leaq    (%r10,%r8), %r10  # src row 1
    leaq    (%r11,%r8), %r11  # dst row 1

.L_row_loop:
    incq    %rbx
    cmpq    %rax, %rbx
    jg      .L_row_loop_end

    # Column loop: j = 1 .. n-2, step 4
    movq    %r10, %rcx        # src row pointer
    movq    %r11, %rdx        # dst row pointer
    addq    $8, %rcx          # j=1
    addq    $8, %rdx

    movq    %r14, %rdi
    subq    $2, %rdi          # n-2
    xorl    %eax, %eax        # j counter

.L_col_loop:
    # Load center (src[i][j..j+3])
    vmovupd (%rcx), %ymm1

    # Load left (src[i][j-1..j+2])
    vmovupd -8(%rcx), %ymm2

    # Load right (src[i][j+1..j+4])
    vmovupd 8(%rcx), %ymm3

    # Load up (src[i-1][j..j+3])
    vmovupd (%rcx,%r8,-1), %ymm4   # -row_stride

    # Load down (src[i+1][j..j+3])
    vmovupd (%rcx,%r8), %ymm5      # +row_stride

    # Sum = center + left + right + up + down
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1

    # Multiply by 0.2
    vmulpd  %ymm0, %ymm1, %ymm1

    # Store to dst
    vmovupd %ymm1, (%rdx)

    # Advance pointers by 4 elements (32 bytes)
    addq    $32, %rcx
    addq    $32, %rdx
    addq    $4, %rax
    cmpq    %rdi, %rax
    jl      .L_col_loop

    # Next row
    addq    %r8, %r10
    addq    %r8, %r11
    xorl    %eax, %eax
    jmp     .L_row_loop

.L_row_loop_end:
.L_kernel_done:
    popq    %rbp
    ret

.section .rodata
.align 16
.LC0:
    .long 0x3fc9999a    # 0.2 as float64 low
    .long 0x3fc9999a    # high (unused for broadcastsd, but keeps alignment)

.size jacobi2d, .-jacobi2d
