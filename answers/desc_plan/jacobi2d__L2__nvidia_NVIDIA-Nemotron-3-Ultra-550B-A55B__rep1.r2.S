.section .rodata
.align 8
const_0_2:
    .double 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    # Prologue: save callee-saved registers (5 pushes keeps stack 16-byte aligned)
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments to callee-saved registers
    movq    %rdx, %r12          # A_base
    movq    %rcx, %r13          # B_base
    movq    %rsi, %r14          # n
    # rdi = tsteps (outer loop counter)

    # Precompute constants
    leaq    (,%r14,8), %r8      # r8 = row_stride = n * 8 (bytes)
    movq    %r14, %r9
    subq    $2, %r9             # r9 = n - 2 (last interior row/col index)
    movq    %r14, %rbx
    subq    $5, %rbx            # rbx = n - 5 (vector loop bound, may be <=0)

    # Broadcast 0.2 to ymm0
    vmovsd  const_0_2(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Outer loop over tsteps
    testq   %rdi, %rdi
    jle     .Louter_end

.Louter_loop:
    # ============================================================
    # Kernel 1: src = A (r12), dst = B (r13)
    # ============================================================
    movq    %r12, %rax          # src_row_center
    movq    %r12, %rdx          # src_row_up
    movq    %r12, %rcx          # src_row_down
    movq    %r13, %rsi          # dst_row
    addq    %r8, %rax           # center = row 1
    addq    %r8, %rcx           # down = row 1
    addq    %r8, %rcx           # down = row 2
    addq    %r8, %rsi           # dst = row 1
    movq    $1, %r10            # i = 1

.Lrow_loop1:
    # Initialize column offset for j=1 (8 bytes)
    movq    $8, %r11

    # --- Vector loop (processes 4 columns per iteration) ---
    testq   %rbx, %rbx
    jle     .Lscalar_loop1

    movq    %rbx, %r15
    shlq    $3, %r15            # r15 = (n-5)*8  (vector loop limit in bytes)

.Lvector_loop1:
    vmovupd -8(%rax,%r11), %ymm1    # vleft   (j-1 .. j+2)
    vmovupd (%rax,%r11), %ymm2      # vcenter (j   .. j+3)
    vmovupd 8(%rax,%r11), %ymm3     # vright  (j+1 .. j+4)
    vmovupd (%rdx,%r11), %ymm4      # vup
    vmovupd (%rcx,%r11), %ymm5      # vdown

    # Sum: center + left + right + up + down
    vaddpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm2, %ymm2

    # Scale by 0.2
    vmulpd  %ymm0, %ymm2, %ymm2

    # Store
    vmovupd %ymm2, (%rsi,%r11)

    addq    $32, %r11
    cmpq    %r15, %r11
    jle     .Lvector_loop1

    # --- Scalar loop (remainder columns) ---
.Lscalar_loop1:
    movq    %r9, %r15
    shlq    $3, %r15            # r15 = (n-2)*8  (scalar loop limit in bytes)

.Lscalar_loop1_loop:
    cmpq    %r15, %r11
    jg      .Lrow_advance1

    vmovsd  -8(%rax,%r11), %xmm1
    vmovsd  (%rax,%r11), %xmm2
    vmovsd  8(%rax,%r11), %xmm3
    vmovsd  (%rdx,%r11), %xmm4
    vmovsd  (%rcx,%r11), %xmm5

    vaddsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm5, %xmm2, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2

    vmovsd  %xmm2, (%rsi,%r11)

    addq    $8, %r11
    jmp     .Lscalar_loop1_loop

.Lrow_advance1:
    addq    %r8, %rax
    addq    %r8, %rdx
    addq    %r8, %rcx
    addq    %r8, %rsi
    incq    %r10
    cmpq    %r9, %r10
    jle     .Lrow_loop1

    # ============================================================
    # Kernel 2: src = B (r13), dst = A (r12)
    # ============================================================
    movq    %r13, %rax
    movq    %r13, %rdx
    movq    %r13, %rcx
    movq    %r12, %rsi
    addq    %r8, %rax
    addq    %r8, %rcx
    addq    %r8, %rcx
    addq    %r8, %rsi
    movq    $1, %r10

.Lrow_loop2:
    # Initialize column offset for j=1 (8 bytes)
    movq    $8, %r11

    testq   %rbx, %rbx
    jle     .Lscalar_loop2

    movq    %rbx, %r15
    shlq    $3, %r15

.Lvector_loop2:
    vmovupd -8(%rax,%r11), %ymm1
    vmovupd (%rax,%r11), %ymm2
    vmovupd 8(%rax,%r11), %ymm3
    vmovupd (%rdx,%r11), %ymm4
    vmovupd (%rcx,%r11), %ymm5

    vaddpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm2, %ymm2

    vmulpd  %ymm0, %ymm2, %ymm2

    vmovupd %ymm2, (%rsi,%r11)

    addq    $32, %r11
    cmpq    %r15, %r11
    jle     .Lvector_loop2

.Lscalar_loop2:
    movq    %r9, %r15
    shlq    $3, %r15

.Lscalar_loop2_loop:
    cmpq    %r15, %r11
    jg      .Lrow_advance2

    vmovsd  -8(%rax,%r11), %xmm1
    vmovsd  (%rax,%r11), %xmm2
    vmovsd  8(%rax,%r11), %xmm3
    vmovsd  (%rdx,%r11), %xmm4
    vmovsd  (%rcx,%r11), %xmm5

    vaddsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm5, %xmm2, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2

    vmovsd  %xmm2, (%rsi,%r11)

    addq    $8, %r11
    jmp     .Lscalar_loop2_loop

.Lrow_advance2:
    addq    %r8, %rax
    addq    %r8, %rdx
    addq    %r8, %rcx
    addq    %r8, %rsi
    incq    %r10
    cmpq    %r9, %r10
    jle     .Lrow_loop2

    # End of two kernels, decrement tsteps
    decq    %rdi
    jne     .Louter_loop

.Louter_end:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size jacobi2d, .-jacobi2d
