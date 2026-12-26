.section .rodata
.align 32
c_0_125: .double 0.125
c_6_0:   .double 6.0

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    # Prologue: save callee-saved registers
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Load constants into YMM registers
    vbroadcastsd c_0_125, %ymm7          # 0.125
    vbroadcastsd c_6_0,   %ymm15         # 6.0

    # Arguments (System V AMD64):
    # %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
    mov     %rdi, %rbx            # tsteps counter
    mov     %rdx, %r10            # src_base (initially A)
    mov     %rcx, %r11            # dst_base (initially B)

    # Compute plane_size = n * n * 8
    mov     %rsi, %rax
    imul    %rsi, %rax
    shl     $3, %rax
    mov     %rax, %r8             # plane_size

    # Compute row_size = n * 8
    mov     %rsi, %rax
    shl     $3, %rax
    mov     %rax, %r9             # row_size

    # Compute vec_iters = (n-2) / 4
    mov     %rsi, %rax
    sub     $2, %rax
    shr     $2, %rax
    mov     %rax, %r14            # vec_iters (constant)

    # rem = (n-2) % 4 will be computed on the fly when needed

.time_step_loop:
    # Pass 1: src = %r10 (A), dst = %r11 (B)
    DO_PASS

    # Swap src and dst for Pass 2
    xchg    %r10, %r11

    # Pass 2: src = %r10 (B), dst = %r11 (A)
    DO_PASS

    dec     %rbx
    jnz     .time_step_loop

    # Epilogue
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

# Macro for one update pass (src in %r10, dst in %r11)
.macro DO_PASS
    # Register usage inside the pass:
    # %r8  = plane_size, %r9 = row_size, %r10 = src_base, %r11 = dst_base
    # %r14 = vec_iters (constant), %rbx = tsteps, %rsi = n
    # %r12 = i, %r13 = j, %r15 = p_dst (temporary)
    # %rax = p_im1, %rcx = p_ip1, %rdx = p_center, %rdi = p_jm1, %rbp = p_jp1

    mov     $1, %r12                    # i = 1
.i_loop:
    mov     $1, %r13                    # j = 1
.j_loop:
    # Compute base pointers for this (i,j)
    mov     %r12, %rax
    imul    %r8, %rax                   # %rax = i * plane_size
    mov     %r13, %rcx
    imul    %r9, %rcx                   # %rcx = j * row_size

    # p_center = src_base + i*plane_size + j*row_size
    lea     (%r10,%rax,%rcx), %rdx

    # p_dst = dst_base + i*plane_size + j*row_size
    lea     (%r11,%rax,%rcx), %r15

    # p_im1 = p_center - plane_size
    lea     -%r8(%rdx), %rax
    # p_ip1 = p_center + plane_size
    lea     %r8(%rdx), %rcx
    # p_jm1 = p_center - row_size
    lea     -%r9(%rdx), %rdi
    # p_jp1 = p_center + row_size
    lea     %r9(%rdx), %rbp

    # Vector loop
    mov     %r14, %r12                  # loop counter = vec_iters
    mov     $8, %r13                    # k_offset = 8 (k=1)
    test    %r12, %r12
    jz      .vec_loop_end
.vec_loop:
    # Load 7 vectors (4 doubles each)
    vmovupd -8(%rdx,%r13), %ymm0        # center_km1
    vmovupd (%rdx,%r13), %ymm1          # center_k
    vmovupd 8(%rdx,%r13), %ymm2         # center_kp1
    vmovupd (%rax,%r13), %ymm3          # im1
    vmovupd (%rcx,%r13), %ymm4          # ip1
    vmovupd (%rdi,%r13), %ymm5          # jm1
    vmovupd (%rbp,%r13), %ymm6          # jp1

    # Compute stencil
    vaddpd  %ymm2, %ymm0, %ymm8         # left + right
    vaddpd  %ymm4, %ymm3, %ymm9         # im1 + ip1
    vaddpd  %ymm6, %ymm5, %ymm10        # jm1 + jp1
    vaddpd  %ymm9, %ymm8, %ymm8
    vaddpd  %ymm10, %ymm8, %ymm8        # sum of six neighbors
    vmulpd  %ymm15, %ymm1, %ymm9        # 6 * center
    vsubpd  %ymm9, %ymm8, %ymm8
    vmulpd  %ymm7, %ymm8, %ymm8         # * 0.125
    vaddpd  %ymm1, %ymm8, %ymm8         # + center

    # Store result
    vmovupd %ymm8, (%r15,%r13)

    add     $32, %r13                   # k_offset += 32 (4 doubles)
    dec     %r12
    jnz     .vec_loop

.vec_loop_end:
    # Scalar remainder loop
    mov     %rsi, %rax
    sub     $2, %rax
    and     $3, %rax                    # rem = (n-2) % 4
    mov     %rax, %r12                  # scalar loop counter
    test    %r12, %r12
    jz      .scalar_loop_end
.scalar_loop:
    vmovsd  -8(%rdx,%r13), %xmm0        # left
    vmovsd  (%rdx,%r13), %xmm1          # center
    vmovsd  8(%rdx,%r13), %xmm2         # right
    vmovsd  (%rax,%r13), %xmm3          # im1
    vmovsd  (%rcx,%r13), %xmm4          # ip1
    vmovsd  (%rdi,%r13), %xmm5          # jm1
    vmovsd  (%rbp,%r13), %xmm6          # jp1

    vaddsd  %xmm2, %xmm0, %xmm7
    vaddsd  %xmm4, %xmm3, %xmm8
    vaddsd  %xmm6, %xmm5, %xmm9
    vaddsd  %xmm8, %xmm7, %xmm7
    vaddsd  %xmm9, %xmm7, %xmm7
    vmulsd  c_6_0, %xmm1, %xmm8         # 6 * center
    vsubsd  %xmm8, %xmm7, %xmm7
    vmulsd  c_0_125, %xmm7, %xmm7       # * 0.125
    vaddsd  %xmm1, %xmm7, %xmm7         # + center

    vmovsd  %xmm7, (%r15,%r13)

    add     $8, %r13
    dec     %r12
    jnz     .scalar_loop

.scalar_loop_end:
    # Next j
    inc     %r13
    mov     %rsi, %rax
    dec     %rax                        # n-1
    cmp     %rax, %r13
    jl      .j_loop

    # Next i
    inc     %r12
    cmp     %rax, %r12
    jl      .i_loop
.endm

.size heat3d, .-heat3d
