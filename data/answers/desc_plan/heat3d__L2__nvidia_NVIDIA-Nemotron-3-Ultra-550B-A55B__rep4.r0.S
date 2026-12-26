.section .rodata
.align 32
const_0_125_vec:
    .quad 0x3fc0000000000000, 0x3fc0000000000000, 0x3fc0000000000000, 0x3fc0000000000000
const_0_25_vec:
    .quad 0x3fd0000000000000, 0x3fd0000000000000, 0x3fd0000000000000, 0x3fd0000000000000

.section .text
.align 16
.globl heat3d
.type heat3d, @function
heat3d:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments into callee-saved registers
    movq    %rdi, %r12        # tsteps
    movq    %rsi, %r13        # n

    # Compute strides in bytes
    leaq    (%rsi,%rsi,8), %rax   # n * 9 (temporary)
    imulq   %rsi, %rax            # n * n * 9? No, let's do properly
    # row_stride = n * 8
    leaq    (%rsi,%rsi,4), %r15   # n * 5? No
    # Better: n * 8
    movq    %rsi, %r15
    shlq    $3, %r15              # row_stride = n * 8

    # plane_stride = n * n * 8 = row_stride * n
    movq    %r15, %r14
    imulq   %r13, %r14            # plane_stride = n * row_stride

    # Load vector constants
    vmovupd const_0_125_vec(%rip), %ymm8   # 0.125 broadcast
    vmovupd const_0_25_vec(%rip), %ymm9    # 0.25 broadcast
    vmovsd  const_0_125_vec(%rip), %xmm10  # scalar 0.125
    vmovsd  const_0_25_vec(%rip), %xmm11   # scalar 0.25

    # Initialize source and destination pointers
    movq    %rdx, %r10        # src = A
    movq    %rcx, %r11        # dst = B

    # Check tsteps
    testq   %r12, %r12
    je      .Ldone

.Ltsteps_loop:
    # Inner loop for two half-steps (A->B then B->A)
    movl    $2, %ecx          # two passes per time step

.Lhalf_step_loop:
    # Outer loop i = 1 to n-2
    movq    $1, %rbx          # i = 1
    movq    %r13, %rax
    subq    $2, %rax          # n-2
    cmpq    %rax, %rbx
    jg      .Lhalf_step_done  # if n-2 < 1, skip (but n>=3 so n-2>=1)

.Li_loop:
    # Middle loop j = 1 to n-2
    movq    $1, %rbp          # j = 1
    movq    %r13, %rax
    subq    $2, %rax          # n-2
    cmpq    %rax, %rbp
    jg      .Lj_done

    # Precompute base addresses for this i
    # base_i = src + i * plane_stride
    movq    %r10, %rax
    imulq   %rbx, %r14, %rdx  # i * plane_stride
    addq    %rdx, %rax
    movq    %rax, %r8         # base_i (center plane base)

    # base_im1 = base_i - plane_stride
    movq    %rax, %r9
    subq    %r14, %r9         # base_im1

    # base_ip1 = base_i + plane_stride
    movq    %rax, %rsi
    addq    %r14, %rsi        # base_ip1

.Lj_loop:
    # Compute row bases for this j
    # j_stride = j * row_stride
    imulq   %rbp, %r15, %rax  # j * row_stride
    movq    %rax, %rdi        # j_stride

    # center_row = base_i + j_stride
    movq    %r8, %rax
    addq    %rdi, %rax
    movq    %rax, %rdx        # center_row base (k=0)

    # im1_row = base_im1 + j_stride
    movq    %r9, %rax
    addq    %rdi, %rax
    movq    %rax, %rsi        # im1_row base

    # ip1_row = base_ip1 + j_stride
    movq    %rsi, %rax        # wait, rsi was base_ip1
    # Actually rsi holds base_ip1 from above
    movq    %rsi, %rax
    addq    %rdi, %rax
    movq    %rax, %rcx        # ip1_row base

    # dst_row = dst + i*plane_stride + j_stride
    movq    %r11, %rax
    addq    %rdx, %rax        # wait, rdx is center_row base? No, rdx is center_row base (src + i*plane + j_stride)
    # dst_row = dst + (center_row - src)
    # center_row - src = i*plane_stride + j_stride
    # So dst_row = dst + i*plane_stride + j_stride
    movq    %r11, %rax
    imulq   %rbx, %r14, %rdx  # i * plane_stride
    addq    %rdx, %rax
    addq    %rdi, %rax        # + j_stride
    movq    %rax, %r8         # dst_row base (k=0)

    # Vectorized k-loop: process 4 elements at a time (k = 1 to n-2, step 4)
    # Number of full vectors: (n-2) >> 2
    movq    %r13, %rax
    subq    $2, %rax          # n-2
    shrq    $2, %rax          # (n-2)/4
    testq   %rax, %rax
    je      .Lvec_done

    # Initialize running pointers at k=1 (offset 8 bytes from row base)
    leaq    8(%rdx), %r9      # center_ptr = center_row + 8
    leaq    8(%rsi), %rsi     # im1_ptr = im1_row + 8
    leaq    8(%rcx), %rcx     # ip1_ptr = ip1_row + 8
    leaq    8(%r8), %r8       # dst_ptr = dst_row + 8

    movq    %rax, %rdi        # vec_count

.Lvec_loop:
    # Load center (4 doubles)
    vmovupd (%r9), %ymm0

    # Load left (k-1): center_ptr - 8
    vmovupd -8(%r9), %ymm1

    # Load right (k+1): center_ptr + 8
    vmovupd 8(%r9), %ymm2

    # Load im1 (i-1, j, k)
    vmovupd (%rsi), %ymm3

    # Load ip1 (i+1, j, k)
    vmovupd (%rcx), %ymm4

    # Load jm1 (i, j-1, k): center_ptr - row_stride
    vmovupd -%r15(%r9), %ymm5

    # Load jp1 (i, j+1, k): center_ptr + row_stride
    vmovupd %r15(%r9), %ymm6

    # sum = left + right
    vaddpd  %ymm2, %ymm1, %ymm1
    # sum += im1
    vaddpd  %ymm3, %ymm1, %ymm1
    # sum += ip1
    vaddpd  %ymm4, %ymm1, %ymm1
    # sum += jm1
    vaddpd  %ymm5, %ymm1, %ymm1
    # sum += jp1
    vaddpd  %ymm6, %ymm1, %ymm1

    # result = 0.25 * center
    vmulpd  %ymm9, %ymm0, %ymm0
    # sum = 0.125 * sum
    vmulpd  %ymm8, %ymm1, %ymm1
    # result += sum
    vaddpd  %ymm1, %ymm0, %ymm0

    # Store result
    vmovupd %ymm0, (%r8)

    # Advance pointers by 32 bytes (4 doubles)
    addq    $32, %r9
    addq    $32, %rsi
    addq    $32, %rcx
    addq    $32, %r8

    decq    %rdi
    jne     .Lvec_loop

.Lvec_done:
    # Scalar remainder loop for k = (1 + vec_count*4) to n-2
    # rem = (n-2) & 3
    movq    %r13, %rax
    subq    $2, %rax          # n-2
    andq    $3, %rax          # rem
    testq   %rax, %rax
    je      .Lj_next

    # Recompute row bases (they were modified in vector loop)
    # center_row base = src + i*plane_stride + j_stride
    movq    %r10, %r9
    imulq   %rbx, %r14, %rdx
    addq    %rdx, %r9
    imulq   %rbp, %r15, %rdx
    addq    %rdx, %r9         # center_row base in r9

    # im1_row base
    movq    %r10, %rsi
    subq    %r14, %rsi        # base_im1
    addq    %rdx, %rsi        # + j_stride

    # ip1_row base
    movq    %r10, %rcx
    addq    %r14, %rcx        # base_ip1
    addq    %rdx, %rcx        # + j_stride

    # dst_row base
    movq    %r11, %r8
    imulq   %rbx, %r14, %rdx
    addq    %rdx, %r8
    imulq   %rbp, %r15, %rdx
    addq    %rdx, %r8

    # Advance to k_start = 1 + vec_count*4
    # vec_count = (n-2) >> 2
    movq    %r13, %rax
    subq    $2, %rax
    shrq    $2, %rax          # vec_count
    shlq    $2, %rax          # vec_count * 4
    addq    $1, %rax          # k_start = 1 + vec_count*4
    shlq    $3, %rax          # byte offset = k_start * 8
    addq    %rax, %r9         # center_ptr
    addq    %rax, %rsi        # im1_ptr
    addq    %rax, %rcx        # ip1_ptr
    addq    %rax, %r8         # dst_ptr

    movq    %rax, %rdi        # save k_start offset? No, rem is in rax originally
    # rem is in rax from earlier (n-2 & 3)
    # But we overwrote rax. Let's recompute rem.
    movq    %r13, %rax
    subq    $2, %rax
    andq    $3, %rax
    movq    %rax, %rdi        # rem counter

.Lscalar_loop:
    # Load center
    vmovsd  (%r9), %xmm0

    # left
    vmovsd  -8(%r9), %xmm1
    # right
    vmovsd  8(%r9), %xmm2
    # im1
    vmovsd  (%rsi), %xmm3
    # ip1
    vmovsd  (%rcx), %xmm4
    # jm1
    vmovsd  -%r15(%r9), %xmm5
    # jp1
    vmovsd  %r15(%r9), %xmm6

    # sum = left + right + im1 + ip1 + jm1 + jp1
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1
    vaddsd  %xmm6, %xmm1, %xmm1

    # center * 0.25
    vmulsd  %xmm11, %xmm0, %xmm0
    # sum * 0.125
    vmulsd  %xmm10, %xmm1, %xmm1
    # result
    vaddsd  %xmm1, %xmm0, %xmm0

    # Store
    vmovsd  %xmm0, (%r8)

    # Advance pointers by 8 bytes
    addq    $8, %r9
    addq    $8, %rsi
    addq    $8, %rcx
    addq    $8, %r8

    decq    %rdi
    jne     .Lscalar_loop

.Lj_next:
    incq    %rbp
    movq    %r13, %rax
    subq    $2, %rax
    cmpq    %rax, %rbp
    jle     .Lj_loop

.Lj_done:
    incq    %rbx
    movq    %r13, %rax
    subq    $2, %rax
    cmpq    %rax, %rbx
    jle     .Li_loop

.Lhalf_step_done:
    # Swap src and dst for next half-step
    xchgq   %r10, %r11
    decl    %ecx
    jne     .Lhalf_step_loop

    decq    %r12
    jne     .Ltsteps_loop

.Ldone:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size heat3d, .-heat3d
