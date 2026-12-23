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
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12        # tsteps
    movq    %rsi, %r13        # n

    # row_stride = n * 8
    movq    %rsi, %r15
    shlq    $3, %r15

    # plane_stride = n * n * 8
    movq    %r15, %r14
    imulq   %r13, %r14

    # n_minus_2 = n - 2
    subq    $2, %r13          # r13 = n_minus_2

    # Precompute vec_count and rem
    movq    %r13, %rax
    shrq    $2, %rax
    movq    %rax, %rbx        # rbx = vec_count (callee-saved)
    movq    %r13, %rax
    andq    $3, %rax
    movq    %rax, %rbp        # rbp = rem (callee-saved)

    # Constants
    vmovupd const_0_125_vec(%rip), %ymm8
    vmovupd const_0_25_vec(%rip), %ymm9
    vmovsd  const_0_125_vec(%rip), %xmm10
    vmovsd  const_0_25_vec(%rip), %xmm11

    movq    %rdx, %r10        # src = A
    movq    %rcx, %r11        # dst = B

    testq   %r12, %r12
    je      .Ldone

.Ltsteps_loop:
    movl    $2, %ecx          # two half-steps

.Lhalf_step_loop:
    # i loop (1 to n_minus_2)
    movq    $1, %rdi          # i
    testq   %r13, %r13
    jle     .Lhalf_step_done

.Li_loop:
    # j loop (1 to n_minus_2)
    movq    $1, %rsi          # j
    testq   %r13, %r13
    jle     .Lj_done

.Lj_loop:
    # Save i and j on stack (8 bytes each)
    pushq   %rdi
    pushq   %rsi

    # Compute j_stride = j * row_stride
    movq    %rsi, %rax
    imulq   %r15, %rax        # j_stride in rax

    # Compute i_plane_offset = i * plane_stride
    movq    %rdi, %rcx
    imulq   %r14, %rcx        # i_plane_offset in rcx

    # Row bases at k=0
    leaq    (%r10, %rcx), %r8
    addq    %rax, %r8         # center_row (r8)
    
    leaq    (%r10, %rcx), %r9
    subq    %r14, %r9
    addq    %rax, %r9         # im1_row (r9)
    
    leaq    (%r10, %rcx), %rdx
    addq    %r14, %rdx
    addq    %rax, %rdx        # ip1_row (rdx)
    
    leaq    (%r11, %rcx), %rcx
    addq    %rax, %rcx        # dst_row (rcx)

    # Vector loop
    testq   %rbx, %rbx
    je      .Lvec_done

    # Initialize running pointers at k=1
    leaq    8(%r8), %r8       # center_ptr
    leaq    8(%r9), %r9       # im1_ptr
    leaq    8(%rdx), %rdx     # ip1_ptr
    leaq    8(%rcx), %rcx     # dst_ptr
    
    movq    %r8, %rax
    subq    %r15, %rax        # jm1_ptr
    movq    %r8, %rsi
    addq    %r15, %rsi        # jp1_ptr

    movq    %rbx, %rdi        # loop counter

.Lvec_loop:
    vmovupd (%r8), %ymm0
    vmovupd -8(%r8), %ymm1
    vmovupd 8(%r8), %ymm2
    vmovupd (%r9), %ymm3
    vmovupd (%rdx), %ymm4
    vmovupd (%rax), %ymm5
    vmovupd (%rsi), %ymm6

    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm1, %ymm1

    vmulpd  %ymm9, %ymm0, %ymm0
    vmulpd  %ymm8, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    vmovupd %ymm0, (%rcx)

    addq    $32, %r8
    addq    $32, %r9
    addq    $32, %rdx
    addq    $32, %rcx
    addq    $32, %rax
    addq    $32, %rsi

    decq    %rdi
    jne     .Lvec_loop

.Lvec_done:
    # Scalar remainder
    testq   %rbp, %rbp
    je      .Lscalar_done

    # Restore i and j from stack
    popq    %rsi              # j
    popq    %rdi              # i

    # Recompute row bases at k=0
    movq    %rsi, %rax
    imulq   %r15, %rax        # j_stride
    
    movq    %rdi, %rcx
    imulq   %r14, %rcx        # i_plane_offset
    
    leaq    (%r10, %rcx), %r8
    addq    %rax, %r8         # center_row
    
    leaq    (%r10, %rcx), %r9
    subq    %r14, %r9
    addq    %rax, %r9         # im1_row
    
    leaq    (%r10, %rcx), %rdx
    addq    %r14, %rdx
    addq    %rax, %rdx        # ip1_row
    
    leaq    (%r11, %rcx), %rcx
    addq    %rax, %rcx        # dst_row

    # Advance to k_start = 1 + vec_count*4
    movq    %rbx, %rax        # vec_count
    shlq    $2, %rax          # *4
    addq    $1, %rax          # +1
    shlq    $3, %rax          # *8 (bytes)
    
    addq    %rax, %r8         # center_ptr
    addq    %rax, %r9         # im1_ptr
    addq    %rax, %rdx        # ip1_ptr
    addq    %rax, %rcx        # dst_ptr

    movq    %r8, %rax
    subq    %r15, %rax        # jm1_ptr
    movq    %r8, %rsi
    addq    %r15, %rsi        # jp1_ptr

    movq    %rbp, %rdi        # rem counter

.Lscalar_loop:
    vmovsd  (%r8), %xmm0
    vmovsd  -8(%r8), %xmm1
    vmovsd  8(%r8), %xmm2
    vmovsd  (%r9), %xmm3
    vmovsd  (%rdx), %xmm4
    vmovsd  (%rax), %xmm5
    vmovsd  (%rsi), %xmm6

    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1
    vaddsd  %xmm6, %xmm1, %xmm1

    vmulsd  %xmm11, %xmm0, %xmm0
    vmulsd  %xmm10, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    vmovsd  %xmm0, (%rcx)

    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %rdx
    addq    $8, %rcx
    addq    $8, %rax
    addq    $8, %rsi

    decq    %rdi
    jne     .Lscalar_loop

    jmp     .Lj_next

.Lscalar_done:
    # Pop saved i,j even if no scalar loop
    popq    %rsi
    popq    %rdi

.Lj_next:
    incq    %rsi
    cmpq    %r13, %rsi
    jle     .Lj_loop

.Lj_done:
    incq    %rdi
    cmpq    %r13, %rdi
    jle     .Li_loop

.Lhalf_step_done:
    xchgq   %r10, %r11
    decl    %ecx
    jne     .Lhalf_step_loop

    decq    %r12
    jne     .Ltsteps_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size heat3d, .-heat3d
