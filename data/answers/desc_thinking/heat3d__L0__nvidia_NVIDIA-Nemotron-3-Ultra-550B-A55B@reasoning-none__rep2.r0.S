# heat3d.S
# x86-64 AVX2 implementation of the 3D heat diffusion kernel.
# GNU assembler, AT&T syntax, System V ABI.

.section .text
.align 32
.globl heat3d
.type heat3d, @function

heat3d:
    # ------------------------------------------------------------
    # Prologue / argument handling (System V AMD64 ABI)
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # ------------------------------------------------------------
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r13          # r13 = tsteps
    movq    %rsi, %r14          # r14 = n
    movq    %rdx, %r12          # r12 = A
    movq    %rcx, %r15          # r15 = B

    # ------------------------------------------------------------
    # Pre-compute constants and strides
    # ------------------------------------------------------------
    movq    %r14, %rax
    imulq   %r14, %rax          # rax = n*n
    movq    %rax, %rbx          # rbx = n*n (plane stride)
    imulq   %r14, %rax          # rax = n*n*n (volume, unused but keep)
    leaq    (%r14,%r14,1), %r8  # r8  = 2*n
    leaq    (%rbx,%rbx,1), %r9  # r9  = 2*n*n

    # Constants
    vmovsd  .LC0(%rip), %xmm0   # 0.125
    vbroadcastsd %xmm0, %ymm0   # ymm0 = 0.125
    vmovsd  .LC1(%rip), %xmm1   # -2.0
    vbroadcastsd %xmm1, %ymm1   # ymm1 = -2.0
    vmovsd  .LC2(%rip), %xmm2   # 1.0
    vbroadcastsd %xmm2, %ymm2   # ymm2 = 1.0

    # ------------------------------------------------------------
    # Time-step loop
    # ------------------------------------------------------------
.L_tstep_loop:
    decq    %r13
    js      .L_tstep_done       # tsteps == 0 (should not happen, tsteps>=1)

    # -------- Pass 1: A -> B ------------------------------------
    movq    %r12, %rdi          # src = A
    movq    %r15, %rsi          # dst = B
    call    .L_compute_pass

    # -------- Pass 2: B -> A ------------------------------------
    movq    %r15, %rdi          # src = B
    movq    %r12, %rsi          # dst = A
    call    .L_compute_pass

    jmp     .L_tstep_loop
.L_tstep_done:

    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# ================================================================
# .L_compute_pass
#   Computes one full interior update: dst = f(src)
#   Arguments (in registers, not stack):
#     rdi = src base pointer
#     rsi = dst base pointer
#   Uses / preserves (callee-saved): rbx, r12, r13, r14, r15, rbp
#   Clobbers: rax, rcx, rdx, r8, r9, r10, r11, ymm0-ymm15
# ================================================================
.align 32
.L_compute_pass:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # r12 = src
    movq    %rsi, %r13          # r13 = dst
    movq    %r14, %rbp          # rbp = n  (saved from outer)

    # Loop limits
    movq    %rbp, %rax
    decq    %rax
    movq    %rax, %r14          # r14 = n-1  (exclusive upper bound for i,j,k)

    # --------------------------------------------------------
    # i-loop
    # --------------------------------------------------------
    movq    $1, %r15            # r15 = i
.L_i_loop:
    cmpq    %r14, %r15
    jge     .L_i_loop_end

    # i*stride
    movq    %r15, %rax
    imulq   %rbx, %rax          # rax = i * n*n
    movq    %rax, %r10          # r10 = i_plane_offset

    # i+/-1 plane offsets
    leaq    -%rbx(%rax), %r11   # r11 = (i-1)*n*n
    leaq    %rbx(%rax), %r8     # r8  = (i+1)*n*n

    # --------------------------------------------------------
    # j-loop
    # --------------------------------------------------------
    movq    $1, %rax            # rax = j
.L_j_loop:
    cmpq    %r14, %rax
    jge     .L_j_loop_end

    # j*stride
    movq    %rax, %rdx
    imulq   %rbp, %rdx          # rdx = j * n
    movq    %rdx, %r9           # r9 = j_stride

    # j+/-1 strides
    leaq    -%rbp(%rdx), %rcx   # rcx = (j-1)*n
    leaq    %rbp(%rdx), %rdi    # rdi = (j+1)*n

    # Base offsets for the 5 planes needed (i-1,i,i+1) x (j-1,j,j+1)
    # We'll compute addresses on the fly inside k-loop.

    # --------------------------------------------------------
    # k-loop (vectorised by 4)
    # --------------------------------------------------------
    movq    $1, %rdx            # rdx = k
.L_k_loop:
    cmpq    %r14, %rdx
    jge     .L_k_loop_end

    # Addresses for the 7 stencil points at this (i,j,k) for 4 consecutive k
    # Layout: src + plane + row + k
    # We'll load 4 doubles (k, k+1, k+2, k+3) for each needed neighbour.

    # Helper macro: load 4 doubles from src+offset into ymm register
    #   LOAD(yreg, base_reg, offset_reg)
    #   vmovupd (base_reg, offset_reg), yreg

    # Centre (i,j,k)
    movq    %r10, %rax
    addq    %r9, %rax
    addq    %rdx, %rax
    leaq    (%r12,%rax), %rax
    vmovupd (%rax), %ymm3       # ymm3 = centre

    # i-1 plane
    movq    %r11, %rax
    addq    %r9, %rax
    addq    %rdx, %rax
    leaq    (%r12,%rax), %rax
    vmovupd (%rax), %ymm4       # ymm4 = i-1

    # i+1 plane
    movq    %r8, %rax
    addq    %r9, %rax
    addq    %rdx, %rax
    leaq    (%r12,%rax), %rax
    vmovupd (%rax), %ymm5       # ymm5 = i+1

    # j-1 row
    movq    %r10, %rax
    addq    %rcx, %rax
    addq    %rdx, %rax
    leaq    (%r12,%rax), %rax
    vmovupd (%rax), %ymm6       # ymm6 = j-1

    # j+1 row
    movq    %r10, %rax
    addq    %rdi, %rax
    addq    %rdx, %rax
    leaq    (%r12,%rax), %rax
    vmovupd (%rax), %ymm7       # ymm7 = j+1

    # k-1 (centre plane, same i,j)
    movq    %r10, %rax
    addq    %r9, %rax
    leaq    -1(%rdx), %rcx
    addq    %rcx, %rax
    leaq    (%r12,%rax), %rax
    vmovupd (%rax), %ymm8       # ymm8 = k-1

    # k+1
    movq    %r10, %rax
    addq    %r9, %rax
    leaq    1(%rdx), %rcx
    addq    %rcx, %rax
    leaq    (%r12,%rax), %rax
    vmovupd (%rax), %ymm9       # ymm9 = k+1

    # --------------------------------------------------------
    # Compute stencil:
    #   0.125 * (i+1 -2*centre + i-1)
    # + 0.125 * (j+1 -2*centre + j-1)
    # + 0.125 * (k+1 -2*centre + k-1)
    # + centre
    # --------------------------------------------------------

    # x-direction (i)
    vmovapd %ymm5, %ymm10       # i+1
    vaddpd  %ymm4, %ymm10, %ymm10   # i+1 + i-1
    vfma213pd %ymm1, %ymm3, %ymm10  # + (-2)*centre => i+1 -2c + i-1
    vmulpd  %ymm0, %ymm10, %ymm10   # *0.125

    # y-direction (j)
    vmovapd %ymm7, %ymm11       # j+1
    vaddpd  %ymm6, %ymm11, %ymm11   # j+1 + j-1
    vfma213pd %ymm1, %ymm3, %ymm11  # + (-2)*centre
    vmulpd  %ymm0, %ymm11, %ymm11   # *0.125

    # z-direction (k)
    vmovapd %ymm9, %ymm12       # k+1
    vaddpd  %ymm8, %ymm12, %ymm12   # k+1 + k-1
    vfma213pd %ymm1, %ymm3, %ymm12  # + (-2)*centre
    vmulpd  %ymm0, %ymm12, %ymm12   # *0.125

    # Sum three directions
    vaddpd  %ymm11, %ymm10, %ymm10
    vaddpd  %ymm12, %ymm10, %ymm10

    # Add centre
    vaddpd  %ymm3, %ymm10, %ymm10

    # Store to dst
    movq    %r10, %rax
    addq    %r9, %rax
    addq    %rdx, %rax
    leaq    (%r13,%rax), %rax
    vmovupd %ymm10, (%rax)

    # Next k (step 4)
    addq    $4, %rdx
    jmp     .L_k_loop
.L_k_loop_end:

    # Next j
    addq    $1, %rax
    jmp     .L_j_loop
.L_j_loop_end:

    # Next i
    addq    $1, %r15
    jmp     .L_i_loop
.L_i_loop_end:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# ------------------------------------------------------------
# Constants
# ------------------------------------------------------------
.section .rodata
.align 32
.LC0: .double 0.125
.LC1: .double -2.0
.LC2: .double 1.0

.size heat3d, .-heat3d
