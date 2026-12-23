.section .rodata
.align 32
CONST_0_125:
    .double 0.125, 0.125, 0.125, 0.125

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    # Prologue: save callee-saved registers and allocate stack frame
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $40, %rsp              # 40 bytes for locals (n-2, n-5, src_i_base, dst_i_base), keeps 16-byte alignment

    # Load constant 0.125 into YMM7
    vmovapd CONST_0_125(%rip), %ymm7

    # Arguments: RDI=tsteps, RSI=n, RDX=A, RCX=B
    # Compute strides
    movq    %rsi, %r8              # %r8 = n
    imulq   $8, %r8                # %r8 = row_stride (n * 8)
    movq    %rsi, %r9
    imulq   %r8, %r9               # %r9 = plane_stride (n * n * 8)

    # Store loop limits on stack
    movq    %rsi, (%rsp)           # n
    subq    $2, (%rsp)             # [rsp] = n - 2
    movq    %rsi, 8(%rsp)
    subq    $5, 8(%rsp)            # [rsp+8] = n - 5

    # Outer loop over tsteps
.L_tsteps_loop:
    # --- Kernel 1: Update B from A (src=%rdx, dst=%rcx) ---
    # Initialize i=1 plane bases
    leaq    (%rdx,%r9), %rsi       # src_i_base = A + plane_stride
    leaq    (%rcx,%r9), %rdi       # dst_i_base = B + plane_stride
    movq    %rsi, 16(%rsp)         # save src_i_base
    movq    %rdi, 24(%rsp)         # save dst_i_base
    movq    $1, %r10               # i = 1
1:  # i_loop
    cmpq    (%rsp), %r10
    jg      2f                     # if i > n-2, exit i_loop

    # Load current plane bases
    movq    16(%rsp), %rsi         # src_i_base
    movq    24(%rsp), %rdi         # dst_i_base

    movq    $1, %r11               # j = 1
3:  # j_loop
    cmpq    (%rsp), %r11
    jg      4f                     # if j > n-2, exit j_loop

    # Setup row pointers for j=1 (k=0)
    leaq    (%rsi,%r8), %r14       # src_i_row     = src_i_base + row_stride
    leaq    (%rdi,%r8), %r15       # dst_row         = dst_i_base + row_stride
    leaq    (%rsi,%r8), %rbx
    subq    %r9, %rbx              # src_im1_row     = src_i_base - plane_stride + row_stride
    leaq    (%rsi,%r8), %r12
    addq    %r9, %r12              # src_ip1_row     = src_i_base + plane_stride + row_stride
    movq    %rsi, %r13             # src_jm1_row     = src_i_base + 0
    leaq    (%rsi,%r8,2), %rsi     # src_jp1_row     = src_i_base + 2*row_stride (overwrites src_i_base)

    # Adjust pointers to k=1 (first interior element)
    addq    $8, %r14
    addq    $8, %rbx
    addq    $8, %r12
    addq    $8, %r13
    addq    $8, %rsi
    addq    $8, %r15

    movq    $1, %rax               # k = 1
5:  # vec_k_loop
    cmpq    8(%rsp), %rax
    jg      6f                     # if k > n-5, exit vector loop

    # Vectorized computation (4 doubles)
    vmovupd -8(%r14), %ymm0        # A[k-1]
    vmovupd (%r14), %ymm1          # A[k]   (center)
    vmovupd 8(%r14), %ymm2         # A[k+1]
    vmovupd (%rbx), %ymm3          # A[i-1][j][k]
    vmovupd (%r12), %ymm4          # A[i+1][j][k]
    vmovupd (%r13), %ymm5          # A[i][j-1][k]
    vmovupd (%rsi), %ymm6          # A[i][j+1][k]

    vaddpd  %ymm1, %ymm1           # center * 2
    vaddpd  %ymm0, %ymm1
    vaddpd  %ymm2, %ymm1
    vaddpd  %ymm3, %ymm1
    vaddpd  %ymm4, %ymm1
    vaddpd  %ymm5, %ymm1
    vaddpd  %ymm6, %ymm1

    vmulpd  %ymm7, %ymm1, %ymm1    # * 0.125

    vmovupd %ymm1, (%r15)          # Store to B

    # Advance pointers by 4 elements (32 bytes)
    addq    $32, %r14
    addq    $32, %rbx
    addq    $32, %r12
    addq    $32, %r13
    addq    $32, %rsi
    addq    $32, %r15
    addq    $4, %rax
    jmp     5b

6:  # scalar_k_loop
    cmpq    (%rsp), %rax
    jg      7f                     # if k > n-2, exit scalar loop

    # Scalar computation (1 double)
    vmovsd  -8(%r14), %xmm0
    vmovsd  (%r14), %xmm1
    vmovsd  8(%r14), %xmm2
    vmovsd  (%rbx), %xmm3
    vmovsd  (%r12), %xmm4
    vmovsd  (%r13), %xmm5
    vmovsd  (%rsi), %xmm6

    vaddsd  %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1
    vaddsd  %xmm2, %xmm1
    vaddsd  %xmm3, %xmm1
    vaddsd  %xmm4, %xmm1
    vaddsd  %xmm5, %xmm1
    vaddsd  %xmm6, %xmm1

    vmulsd  %xmm7, %xmm1, %xmm1
    vmovsd  %xmm1, (%r15)

    # Advance pointers by 1 element (8 bytes)
    addq    $8, %r14
    addq    $8, %rbx
    addq    $8, %r12
    addq    $8, %r13
    addq    $8, %rsi
    addq    $8, %r15
    incq    %rax
    jmp     6b

7:  # k_loop_end
    # Advance row pointers by row_stride for next j
    addq    %r8, %r14
    addq    %r8, %rbx
    addq    %r8, %r12
    addq    %r8, %r13
    addq    %r8, %rsi
    addq    %r8, %r15
    incq    %r11
    jmp     3b

4:  # j_loop_end
    # Advance plane bases by plane_stride for next i
    addq    %r9, 16(%rsp)
    addq    %r9, 24(%rsp)
    incq    %r10
    jmp     1b

2:  # i_loop_end (Kernel 1 done)

    # Swap A and B pointers for Kernel 2
    xchgq   %rdx, %rcx

    # --- Kernel 2: Update A from B (src=%rdx, dst=%rcx) ---
    # Initialize i=1 plane bases (now src=B, dst=A)
    leaq    (%rdx,%r9), %rsi
    leaq    (%rcx,%r9), %rdi
    movq    %rsi, 16(%rsp)
    movq    %rdi, 24(%rsp)
    movq    $1, %r10
1:  # i_loop
    cmpq    (%rsp), %r10
    jg      2f

    movq    16(%rsp), %rsi
    movq    24(%rsp), %rdi

    movq    $1, %r11
3:  # j_loop
    cmpq    (%rsp), %r11
    jg      4f

    leaq    (%rsi,%r8), %r14
    leaq    (%rdi,%r8), %r15
    leaq    (%rsi,%r8), %rbx
    subq    %r9, %rbx
    leaq    (%rsi,%r8), %r12
    addq    %r9, %r12
    movq    %rsi, %r13
    leaq    (%rsi,%r8,2), %rsi

    addq    $8, %r14
    addq    $8, %rbx
    addq    $8, %r12
    addq    $8, %r13
    addq    $8, %rsi
    addq    $8, %r15

    movq    $1, %rax
5:  # vec_k_loop
    cmpq    8(%rsp), %rax
    jg      6f

    vmovupd -8(%r14), %ymm0
    vmovupd (%r14), %ymm1
    vmovupd 8(%r14), %ymm2
    vmovupd (%rbx), %ymm3
    vmovupd (%r12), %ymm4
    vmovupd (%r13), %ymm5
    vmovupd (%rsi), %ymm6

    vaddpd  %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1
    vaddpd  %ymm2, %ymm1
    vaddpd  %ymm3, %ymm1
    vaddpd  %ymm4, %ymm1
    vaddpd  %ymm5, %ymm1
    vaddpd  %ymm6, %ymm1

    vmulpd  %ymm7, %ymm1, %ymm1
    vmovupd %ymm1, (%r15)

    addq    $32, %r14
    addq    $32, %rbx
    addq    $32, %r12
    addq    $32, %r13
    addq    $32, %rsi
    addq    $32, %r15
    addq    $4, %rax
    jmp     5b

6:  # scalar_k_loop
    cmpq    (%rsp), %rax
    jg      7f

    vmovsd  -8(%r14), %xmm0
    vmovsd  (%r14), %xmm1
    vmovsd  8(%r14), %xmm2
    vmovsd  (%rbx), %xmm3
    vmovsd  (%r12), %xmm4
    vmovsd  (%r13), %xmm5
    vmovsd  (%rsi), %xmm6

    vaddsd  %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1
    vaddsd  %xmm2, %xmm1
    vaddsd  %xmm3, %xmm1
    vaddsd  %xmm4, %xmm1
    vaddsd  %xmm5, %xmm1
    vaddsd  %xmm6, %xmm1

    vmulsd  %xmm7, %xmm1, %xmm1
    vmovsd  %xmm1, (%r15)

    addq    $8, %r14
    addq    $8, %rbx
    addq    $8, %r12
    addq    $8, %r13
    addq    $8, %rsi
    addq    $8, %r15
    incq    %rax
    jmp     6b

7:  # k_loop_end
    addq    %r8, %r14
    addq    %r8, %rbx
    addq    %r8, %r12
    addq    %r8, %r13
    addq    %r8, %rsi
    addq    %r8, %r15
    incq    %r11
    jmp     3b

4:  # j_loop_end
    addq    %r9, 16(%rsp)
    addq    %r9, 24(%rsp)
    incq    %r10
    jmp     1b

2:  # i_loop_end (Kernel 2 done)

    # Restore original pointer order (A in RDX, B in RCX)
    xchgq   %rdx, %rcx

    # Decrement tsteps and loop
    decq    %rdi
    jnz     .L_tsteps_loop

    # Epilogue
    vzeroupper
    addq    $40, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size heat3d, .-heat3d
