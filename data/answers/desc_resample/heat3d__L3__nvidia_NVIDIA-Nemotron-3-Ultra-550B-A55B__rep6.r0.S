.section .rodata
.align 32
const_0_25:
    .double 0.25, 0.25, 0.25, 0.25
const_0_125:
    .double 0.125, 0.125, 0.125, 0.125

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    # Load vector constants
    vmovapd const_0_25(%rip), %ymm0        # 0.25 in all lanes
    vmovapd const_0_125(%rip), %ymm1       # 0.125 in all lanes
    # Load scalar constants (low 64 bits of the above)
    vmovsd  const_0_25(%rip), %xmm7        # 0.25
    vmovsd  const_0_125(%rip), %xmm8       # 0.125

    # Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    movq    %rdi, %r11                     # r11 = tsteps
    salq    $1, %r11                       # r11 = 2 * tsteps (total sweeps)
    movq    %rsi, %rbx                     # rbx = n
    movq    %rdx, %r12                     # r12 = src_base (A)
    movq    %rcx, %r13                     # r13 = dst_base (B)

    # Compute strides in bytes
    leaq    (,%rbx,8), %r14                # r14 = stride_j = n * 8
    movq    %rbx, %rax
    imulq   %rbx, %rax                     # rax = n * n
    salq    $3, %rax                       # rax = n * n * 8
    movq    %rax, %r15                     # r15 = stride_i = n * n * 8

    # Precompute k_limit_offset for vector loop = (n-5)*8 (negative if n<6)
    leaq    -5(%rbx), %rax
    salq    $3, %rax
    movq    %rax, %rbp                     # rbp = k_limit_offset

    # Main sweep loop (2 * tsteps iterations)
sweep_loop:
    # i loop from 1 to n-2
    movq    $1, %r8                        # i = 1
    movq    %rbx, %rax
    subq    $2, %rax                       # rax = n-2 (loop limit for i and j)

i_loop:
    cmpq    %rax, %r8
    jg      i_loop_end

    # base_i_src = src_base + i * stride_i
    # base_i_dst = dst_base + i * stride_i
    movq    %r8, %rax
    imulq   %r15, %rax
    movq    %r12, %rsi
    addq    %rax, %rsi                     # rsi = base_i_src
    movq    %r13, %rdi
    addq    %rax, %rdi                     # rdi = base_i_dst

    # j loop from 1 to n-2
    movq    $1, %r9                        # j = 1
j_loop:
    cmpq    %rax, %r9
    jg      j_loop_end

    # base_ij_src = base_i_src + j * stride_j
    # base_ij_dst = base_i_dst + j * stride_j
    movq    %r9, %rcx
    imulq   %r14, %rcx
    movq    %rsi, %rdx
    addq    %rcx, %rdx                     # rdx = center_src (base_ij_src)
    # center_dst = center_src + (dst_base - src_base) = rdx + (r13 - r12)

    # Compute neighbor row base pointers
    movq    %rdx, %rsi                     # rsi = center_src
    movq    %rsi, %rdi
    subq    %r14, %rdi                     # rdi = up_src
    movq    %rsi, %rax
    addq    %r14, %rax                     # rax = down_src
    movq    %rsi, %rcx
    subq    %r15, %rcx                     # rcx = front_src
    movq    %rsi, %rdx
    addq    %r15, %rdx                     # rdx = back_src
    # Now: rsi=center, rdi=up, rax=down, rcx=front, rdx=back

    # Vectorized k loop (step 4)
    movq    $8, %r10                       # k_offset = 1 * 8 (k=1)
    vmovapd %ymm0, %ymm2                   # ymm2 = 0.25
    vmovapd %ymm1, %ymm3                   # ymm3 = 0.125

k_vec_loop:
    cmpq    %rbp, %r10
    jg      k_vec_loop_end

    # Load 7 vectors: center, left, right, up, down, front, back
    vmovupd (%rsi,%r10), %ymm4             # center
    vmovupd -8(%rsi,%r10), %ymm5           # left (k-1)
    vmovupd 8(%rsi,%r10), %ymm6            # right (k+1)
    vmovupd (%rdi,%r10), %ymm7             # up
    vmovupd (%rax,%r10), %ymm8             # down
    vmovupd (%rcx,%r10), %ymm9             # front
    vmovupd (%rdx,%r10), %ymm10            # back

    # sum6 = left + right + up + down + front + back
    vaddpd  %ymm5, %ymm6, %ymm11           # left+right
    vaddpd  %ymm7, %ymm8, %ymm12           # up+down
    vaddpd  %ymm9, %ymm10, %ymm13          # front+back
    vaddpd  %ymm11, %ymm12, %ymm11         # left+right+up+down
    vaddpd  %ymm13, %ymm11, %ymm11         # sum6

    # sum6 * 0.125
    vmulpd  %ymm3, %ymm11, %ymm11
    # center * 0.25
    vmulpd  %ymm2, %ymm4, %ymm4
    # result = center*0.25 + sum6*0.125
    vaddpd  %ymm11, %ymm4, %ymm4

    # Store to dst: dst_ptr = dst_base + (center_src - src_base) + k_offset
    movq    %rsi, %rdi
    subq    %r12, %rdi
    addq    %r13, %rdi
    addq    %r10, %rdi
    vmovupd %ymm4, (%rdi)

    addq    $32, %r10                      # advance by 4 doubles (32 bytes)
    jmp     k_vec_loop

k_vec_loop_end:
    # Transition from AVX to SSE: avoid penalty
    vzeroupper

    # Scalar remainder loop for k
    # Compute scalar limit = (n-2)*8
    leaq    -2(%rbx), %rax
    salq    $3, %rax                       # rax = (n-2)*8

    # Recompute neighbor bases (they were overwritten)
    movq    %rsi, %rdi
    subq    %r14, %rdi                     # up_src
    movq    %rsi, %rcx
    addq    %r14, %rcx                     # down_src
    movq    %rsi, %rdx
    subq    %r15, %rdx                     # front_src
    # back_src = rsi + r15 (compute on the fly)

k_scalar_loop:
    cmpq    %rax, %r10
    jg      k_scalar_loop_end

    # Load center, left, right
    vmovsd  (%rsi,%r10), %xmm0             # center
    vmovsd  -8(%rsi,%r10), %xmm1           # left
    vmovsd  8(%rsi,%r10), %xmm2            # right

    # Load up, down, front
    vmovsd  (%rdi,%r10), %xmm3             # up
    vmovsd  (%rcx,%r10), %xmm4             # down
    vmovsd  (%rdx,%r10), %xmm5             # front

    # Load back: address = rsi + r15 + r10
    leaq    (%rsi,%r10), %r11
    addq    %r15, %r11
    vmovsd  (%r11), %xmm6                  # back

    # sum6 = left+right+up+down+front+back
    vaddsd  %xmm1, %xmm2, %xmm9            # left+right
    vaddsd  %xmm3, %xmm4, %xmm10           # up+down
    vaddsd  %xmm5, %xmm6, %xmm11           # front+back
    vaddsd  %xmm9, %xmm10, %xmm9
    vaddsd  %xmm11, %xmm9, %xmm9           # sum6

    # sum6 * 0.125
    vmulsd  %xmm8, %xmm9, %xmm9
    # center * 0.25
    vmulsd  %xmm7, %xmm0, %xmm0
    # result
    vaddsd  %xmm9, %xmm0, %xmm0

    # Store to dst
    leaq    (%rsi,%r10), %r11
    subq    %r12, %r11
    addq    %r13, %r11
    vmovsd  %xmm0, (%r11)

    addq    $8, %r10                       # next k
    jmp     k_scalar_loop

k_scalar_loop_end:
    # Next j
    incq    %r9
    jmp     j_loop

j_loop_end:
    # Next i
    incq    %r8
    jmp     i_loop

i_loop_end:
    # Sweep done: swap src and dst
    xchgq   %r12, %r13
    decq    %r11
    jnz     sweep_loop

    # Epilogue: restore callee-saved registers
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
