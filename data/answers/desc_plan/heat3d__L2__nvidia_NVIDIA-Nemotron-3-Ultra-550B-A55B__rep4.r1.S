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
    # row_stride = n * 8
    movq    %rsi, %r15
    shlq    $3, %r15          # row_stride = n * 8

    # plane_stride = n * n * 8 = row_stride * n
    movq    %r15, %r14
    imulq   %r13, %r14        # plane_stride = n * row_stride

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
    jg      .Lhalf_step_done  # if n-2 < 1, skip (n>=3 so n-2>=1)

.Li_loop:
    # Middle loop j = 1 to n-2
    movq    $1, %rbp          # j = 1
    movq    %r13, %rax
    subq    $2, %rax          # n-2
    cmpq    %rax, %rbp
    jg      .Lj_done

.Lj_loop:
    # Compute row bases for this (i,j)
    # j_stride = j * row_stride
    imulq   %rbp, %r15, %rdi  # j_stride in rdi

    # i_plane_offset = i * plane_stride
    imulq   %rbx, %r14, %rax  # i_plane_offset in rax

    # center_row = src + i_plane_offset + j_stride
    leaq    (%r10,%rax,%rdi), %r9   # center_row base (k=0) in r9

    # im1_row = src + i_plane_offset - plane_stride + j_stride
    leaq    (%r10,%rax,%rdi), %rsi
    subq    %r14, %rsi              # im1_row base in rsi

    # ip1_row = src + i_plane_offset + plane_stride + j_stride
    leaq    (%r10,%rax,%rdi), %rcx
    addq    %r14, %rcx              # ip1_row base in rcx

    # dst_row = dst + i_plane_offset + j_stride
    leaq    (%r11,%rax,%rdi), %r8   # dst_row base in r8

    # Vectorized k-loop: process 4 elements at a time (k = 1 to n-2, step 4)
    # Number of full vectors: (n-2) >> 2
    movq    %r13, %rax
    subq    $2, %rax          # n-2
    shrq    $2, %rax          # (n-2)/4
    testq   %rax, %rax
    je      .Lvec_done

    # Initialize running pointers at k=1 (offset 8 bytes from row base)
    leaq    8(%r9), %r9       # center_ptr
    leaq    8(%rsi), %rsi     # im1_ptr
    leaq    8(%rcx), %rcx     # ip1_ptr
    leaq    8(%r8), %r8       # dst_ptr
    # jm1_ptr = center_ptr - row_stride
    movq    %r9, %rax
    subq    %r15, %rax        # jm1_ptr in rax
    # jp1_ptr = center_ptr + row_stride
    movq    %r9, %rdx
    addq    %r15, %rdx        # jp1_ptr in rdx

    movq    %rax, %rdi        # save jm1_ptr? No, we need vec_count. Use rdi for vec_count.
    # Actually we have vec_count in rax originally. Let's move vec_count to rdi.
    movq    %rax, %rdi        # vec_count in rdi (but rax was vec_count? Wait, we overwrote rax with jm1_ptr)
    # We lost vec_count. Need to recompute or save earlier.
    # Better: compute vec_count into a register that we don't overwrite.
    # Let's recompute vec_count after setting up pointers? Or save vec_count before.
    # We'll recompute vec_count here:
    movq    %r13, %rax
    subq    $2, %rax
    shrq    $2, %rax
    movq    %rax, %rdi        # vec_count in rdi

    # Now rax and rdx hold jm1_ptr and jp1_ptr.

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

    # Load jm1 (i, j-1, k)
    vmovupd (%rax), %ymm5

    # Load jp1 (i, j+1, k)
    vmovupd (%rdx), %ymm6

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
    addq    $32, %rax
    addq    $32, %rdx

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
    # j_stride = j * row_stride
    imulq   %rbp, %r15, %rdi  # j_stride in rdi
    # i_plane_offset = i * plane_stride
    imulq   %rbx, %r14, %rax  # i_plane_offset in rax

    # center_row = src + i_plane_offset + j_stride
    leaq    (%r10,%rax,%rdi), %r9   # center_row base in r9
    # im1_row = src + i_plane_offset - plane_stride + j_stride
    leaq    (%r10,%rax,%rdi), %rsi
    subq    %r14, %rsi              # im1_row base in rsi
    # ip1_row = src + i_plane_offset + plane_stride + j_stride
    leaq    (%r10,%rax,%rdi), %rcx
    addq    %r14, %rcx              # ip1_row base in rcx
    # dst_row = dst + i_plane_offset + j_stride
    leaq    (%r11,%rax,%rdi), %r8   # dst_row base in r8

    # Advance to k_start = 1 + vec_count*4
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

    # jm1_ptr = center_ptr - row_stride
    movq    %r9, %rax
    subq    %r15, %rax
    # jp1_ptr = center_ptr + row_stride
    movq    %r9, %rdx
    addq    %r15, %rdx

    # rem counter
    movq    %r13, %rdi
    subq    $2, %rdi
    andq    $3, %rdi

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
    vmovsd  (%rax), %xmm5
    # jp1
    vmovsd  (%rdx), %xmm6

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
    addq    $8, %rax
    addq    $8, %rdx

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
