    .text
    .globl heat3d
    .type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# System V AMD64 calling convention:
#   RDI = tsteps, RSI = n, RDX = A, RCX = B
# A and B are n x n x n arrays, last index fastest: (i*n + j)*n + k.
# Interior indices: 1 <= i,j,k <= n-2.
# Repeat tsteps times:
#   B = A + 0.125 * (laplacian of A)
#   A = B + 0.125 * (laplacian of B)
# Boundaries unchanged.

heat3d:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers
    movq    %rdi, %r14        # tsteps
    movq    %rsi, %r13        # n
    movq    %rdx, %r12        # A
    movq    %rcx, %r15        # B

    # Compute n2 = n * n
    movq    %r13, %rbx
    imulq   %r13, %rbx        # RBX = n2 (elements)

    # Constants
    vmovsd  .LC_125(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm5     # YMM5 = 0.125
    vmovsd  .LC_2(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm6     # YMM6 = 2.0

.L_tstep_loop:
    # Pass 1: src=A (%r12), dst=B (%r15)
    movq    %r12, %rdi
    movq    %r15, %rsi
    call    .L_pass

    # Pass 2: src=B (%r15), dst=A (%r12)
    movq    %r15, %rdi
    movq    %r12, %rsi
    call    .L_pass

    decq    %r14
    jnz     .L_tstep_loop

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

# -----------------------------------------------------------------
# .L_pass(%rdi = src base, %rsi = dst base)
# Computes one 3D stencil pass: dst = src + 0.125 * laplacian(src)
# Uses globals (preserved across calls):
#   RBX = n2 (elements)
#   R13 = n
#   YMM5 = 0.125
#   YMM6 = 2.0
# Clobbers: RAX, RCX, RDX, R8, R9, R10, R11, YMM0-YMM4, YMM7-YMM9
# Preserves: RBX, R12, R13, R14, R15, RBP, YMM5, YMM6
# -----------------------------------------------------------------
.L_pass:
    # Compute n_bytes = n*8 and n2_bytes = n2*8
    movq    %r13, %rax
    salq    $3, %rax
    movq    %rax, %r10        # R10 = n_bytes
    movq    %rbx, %rax
    salq    $3, %rax
    movq    %rax, %r11        # R11 = n2_bytes

    # R8 = i, R9 = j
    movq    $1, %r8
.L_i_loop:
    cmpq    %r13, %r8
    jge     .L_i_end_ret

    # i*n
    movq    %r8, %rax
    imulq   %r13, %rax
    movq    %rax, %rcx        # RCX = i*n

    movq    $1, %r9
.L_j_loop:
    cmpq    %r13, %r9
    jge     .L_j_end

    # base_row = (i*n + j)*n
    movq    %rcx, %rax
    addq    %r9, %rax
    imulq   %r13, %rax
    movq    %rax, %rbp        # RBP = base_row (elements)

    movq    $1, %rax          # k
.L_k_loop:
    # Check if we can process 4 elements: k+3 <= n-2  <=> k+3 < n
    leaq    3(%rax), %rdx
    cmpq    %r13, %rdx
    jl      .L_k_vec
    # Scalar remainder
    jmp     .L_k_scalar

.L_k_vec:
    # k in RAX, base_row in RBP, src in RDI, dst in RSI
    # n_bytes in R10, n2_bytes in R11
    # Compute center_addr = src + (base_row + k)*8
    leaq    (%rdi,%rbp,8), %rcx       # src + base_row*8
    leaq    (%rcx,%rax,8), %rcx       # + k*8 -> RCX = center_addr

    # Load center
    vmovupd (%rcx), %ymm0             # YMM0 = center

    # im1 = center - n2_bytes
    movq    %rcx, %rdx
    subq    %r11, %rdx
    vmovupd (%rdx), %ymm1             # YMM1 = im1

    # ip1 = center + n2_bytes
    leaq    (%rcx,%r11), %rdx
    vmovupd (%rdx), %ymm2             # YMM2 = ip1

    # jm1 = center - n_bytes
    movq    %rcx, %rdx
    subq    %r10, %rdx
    vmovupd (%rdx), %ymm3             # YMM3 = jm1

    # jp1 = center + n_bytes
    leaq    (%rcx,%r10), %rdx
    vmovupd (%rdx), %ymm4             # YMM4 = jp1

    # km1 = center - 8
    leaq    -8(%rcx), %rdx
    vmovupd (%rdx), %ymm7             # YMM7 = km1

    # kp1 = center + 8
    leaq    8(%rcx), %rdx
    vmovupd (%rdx), %ymm8             # YMM8 = kp1

    # Compute 2*center
    vmulpd  %ymm6, %ymm0, %ymm9       # YMM9 = 2*center

    # d2i = im1 + ip1 - 2*center
    vaddpd  %ymm1, %ymm2, %ymm1
    vsubpd  %ymm9, %ymm1, %ymm1       # YMM1 = d2i

    # d2j = jm1 + jp1 - 2*center
    vaddpd  %ymm3, %ymm4, %ymm3
    vsubpd  %ymm9, %ymm3, %ymm3       # YMM3 = d2j

    # d2k = km1 + kp1 - 2*center
    vaddpd  %ymm7, %ymm8, %ymm7
    vsubpd  %ymm9, %ymm7, %ymm7       # YMM7 = d2k

    # Sum = d2i + d2j + d2k
    vaddpd  %ymm1, %ymm3, %ymm1
    vaddpd  %ymm7, %ymm1, %ymm1       # YMM1 = laplacian

    # Multiply by 0.125
    vmulpd  %ymm5, %ymm1, %ymm1

    # dst = center + 0.125*laplacian
    vaddpd  %ymm0, %ymm1, %ymm0       # YMM0 = result

    # Store to dst: dst_addr = dst + (base_row + k)*8
    leaq    (%rsi,%rbp,8), %rdx
    leaq    (%rdx,%rax,8), %rdx       # RDX = dst_addr
    vmovupd %ymm0, (%rdx)

    # Next k: k += 4
    addq    $4, %rax
    jmp     .L_k_loop

.L_k_scalar:
    # Scalar computation for remaining k (1, 2, or 3 elements)
    # idx = base_row + k
    movq    %rbp, %rcx
    addq    %rax, %rcx        # RCX = idx (elements)

    # Load center
    vmovsd  (%rdi,%rcx,8), %xmm0

    # im1
    movq    %rcx, %rdx
    subq    %rbx, %rdx        # idx - n2
    vmovsd  (%rdi,%rdx,8), %xmm1

    # ip1
    addq    %rbx, %rdx
    addq    %rbx, %rdx        # idx + n2
    vmovsd  (%rdi,%rdx,8), %xmm2
    subq    %rbx, %rdx        # back to idx

    # jm1
    subq    %r13, %rdx        # idx - n
    vmovsd  (%rdi,%rdx,8), %xmm3

    # jp1
    addq    %r13, %rdx
    addq    %r13, %rdx        # idx + n
    vmovsd  (%rdi,%rdx,8), %xmm4
    subq    %r13, %rdx        # back to idx

    # km1
    subq    $1, %rdx          # idx - 1
    vmovsd  (%rdi,%rdx,8), %xmm7

    # kp1
    addq    $2, %rdx          # idx + 1
    vmovsd  (%rdi,%rdx,8), %xmm8
    subq    $1, %rdx          # back to idx

    # Compute scalar
    # d2i = im1 + ip1 - 2*center
    vaddsd  %xmm1, %xmm2, %xmm1
    vmulsd  %xmm6, %xmm0, %xmm9   # 2*center (XMM6 is low 64 bits of YMM6)
    vsubsd  %xmm9, %xmm1, %xmm1

    # d2j = jm1 + jp1 - 2*center
    vaddsd  %xmm3, %xmm4, %xmm3
    vsubsd  %xmm9, %xmm3, %xmm3

    # d2k = km1 + kp1 - 2*center
    vaddsd  %xmm7, %xmm8, %xmm7
    vsubsd  %xmm9, %xmm7, %xmm7

    # sum
    vaddsd  %xmm1, %xmm3, %xmm1
    vaddsd  %xmm7, %xmm1, %xmm1

    # *0.125
    vmulsd  %xmm5, %xmm1, %xmm1

    # result = center + ...
    vaddsd  %xmm0, %xmm1, %xmm0

    # store
    vmovsd  %xmm0, (%rsi,%rcx,8)

    incq    %rax
    jmp     .L_k_loop

.L_j_end:
    incq    %r9
    jmp     .L_j_loop
.L_i_end:
    incq    %r8
    jmp     .L_i_loop
.L_i_end_ret:
    ret

    .section .rodata
    .align 16
.LC_125: .double 0.125
.LC_2:   .double 2.0

