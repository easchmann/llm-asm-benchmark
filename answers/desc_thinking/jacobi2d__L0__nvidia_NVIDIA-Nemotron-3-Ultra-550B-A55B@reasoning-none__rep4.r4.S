.file "jacobi2d.s"
.text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
.cfi_startproc
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    pushq   %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16
    pushq   %rbp
    .cfi_def_cfa_offset 24
    .cfi_offset %rbp, -24
    pushq   %r12
    .cfi_def_cfa_offset 32
    .cfi_offset %r12, -32
    pushq   %r13
    .cfi_def_cfa_offset 40
    .cfi_offset %r13, -40
    pushq   %r14
    .cfi_def_cfa_offset 48
    .cfi_offset %r14, -48
    pushq   %r15
    .cfi_def_cfa_offset 56
    .cfi_offset %r15, -56

    movq    %rdi, %r15        # tsteps
    movq    %rsi, %r14        # n
    movq    %rdx, %r12        # A
    movq    %rcx, %r13        # B

    # Precompute stride = n*8
    imulq   $8, %r14, %rbp    # stride in bytes
    # Precompute (n-2) for loop bounds
    leaq    -2(%r14), %rbx    # n-2

    vmovsd  .LC0(%rip), %xmm0 # load 0.2 as double
    vmovapd %xmm0, %xmm1
    vunpcklpd %xmm1, %xmm1, %xmm1 # broadcast to 128-bit
    vinsertf128 $1, %xmm1, %ymm1, %ymm1 # broadcast to 256-bit

.L_tloop:
    # --- Step 1: B = jacobi(A) ---
    movq    %r12, %rdi        # src = A
    movq    %r13, %rsi        # dst = B
    call    .L_kernel

    # --- Step 2: A = jacobi(B) ---
    movq    %r13, %rdi        # src = B
    movq    %r12, %rsi        # dst = A
    call    .L_kernel

    decq    %r15
    jne     .L_tloop

    popq    %r15
    .cfi_def_cfa_offset 48
    popq    %r14
    .cfi_def_cfa_offset 40
    popq    %r13
    .cfi_def_cfa_offset 32
    popq    %r12
    .cfi_def_cfa_offset 24
    popq    %rbp
    .cfi_def_cfa_offset 16
    popq    %rbx
    .cfi_def_cfa_offset 8
    ret

# Kernel: computes dst[1..n-2][1..n-2] = 0.2 * (src + left + right + up + down)
# rdi = src base, rsi = dst base
# uses: r14=n, rbp=stride, rbx=n-2, ymm1=0.2
# clobbers: rax, rcx, rdx, r8, r9, r10, r11, ymm0-ymm15
.L_kernel:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq    %r15

    movq    %rdi, %r12        # src
    movq    %rsi, %r13        # dst
    movq    %rbp, %r14        # stride
    movq    %rbx, %r15        # n-2

    xorq    %rax, %rax        # i = 1
    incq    %rax
.L_i_loop:
    # row pointers: src_i = src + i*stride, etc.
    leaq    (%r12,%rax,8), %r8        # src_i (center row)
    leaq    (%r8,%r14), %r9           # src_i+1 (down)
    leaq    (%r8), %r10               # base for up
    subq    %r14, %r10                # src_i-1 (up)
    leaq    (%r13,%rax,8), %r11       # dst_i

    xorq    %rdx, %rdx                # j = 1
    incq    %rdx
.L_j_loop:
    # load center, left, right, up, down (4 doubles each)
    vmovupd (%r8,%rdx,8), %ymm0       # center
    vmovupd -8(%r8,%rdx,8), %ymm2     # left
    vmovupd 8(%r8,%rdx,8), %ymm3      # right
    vmovupd (%r9,%rdx,8), %ymm4       # down
    vmovupd (%r10,%rdx,8), %ymm5      # up

    # sum = center + left + right + down + up
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm0, %ymm0

    # multiply by 0.2
    vmulpd  %ymm1, %ymm0, %ymm0

    vmovupd %ymm0, (%r11,%rdx,8)      # store to dst

    addq    $4, %rdx                  # j += 4
    cmpq    %r15, %rdx
    jl      .L_j_loop

    # remainder loop for j
    movq    %r14, %rcx                # n
    subq    $2, %rcx                  # n-2
    cmpq    %rcx, %rdx
    jge     .L_i_next

.L_j_rem:
    vmovsd  (%r8,%rdx,8), %xmm0       # center
    vmovsd  -8(%r8,%rdx,8), %xmm2     # left
    vmovsd  8(%r8,%rdx,8), %xmm3      # right
    vmovsd  (%r9,%rdx,8), %xmm4       # down
    vmovsd  (%r10,%rdx,8), %xmm5      # up

    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vaddsd  %xmm5, %xmm0, %xmm0

    vmulsd  %xmm1, %xmm0, %xmm0       # xmm1 has 0.2 in low 64 bits

    vmovsd  %xmm0, (%r11,%rdx,8)

    incq    %rdx
    cmpq    %rcx, %rdx
    jl      .L_j_rem

.L_i_next:
    incq    %rax
    cmpq    %r15, %rax
    jl      .L_i_loop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.cfi_endproc
.size jacobi2d, .-jacobi2d

.section .rodata
.align 32
.LC0:
    .long   0x9a209a84      # low 32 bits of 0.2 double
    .long   0x3fc99999      # high 32 bits of 0.2 double

