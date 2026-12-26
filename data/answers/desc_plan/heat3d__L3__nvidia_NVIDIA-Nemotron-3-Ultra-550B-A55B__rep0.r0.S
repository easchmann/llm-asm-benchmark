.section .rodata
.align 32
const6_vec:
    .double 6.0, 6.0, 6.0, 6.0
const0_125_vec:
    .double 0.125, 0.125, 0.125, 0.125
const6_scalar:
    .double 6.0
const0_125_scalar:
    .double 0.125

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
    subq    $16, %rsp              # space for n_minus_2 (rsp) and n_minus_5 (rsp+8)

    # Move arguments to callee-saved registers
    movq    %rdi, %r12             # r12 = tsteps
    movq    %rsi, %r13             # r13 = n
    movq    %rdx, %r14             # r14 = A
    movq    %rcx, %r15             # r15 = B

    # half_steps = 2 * tsteps
    salq    $1, %r12               # r12 = 2 * tsteps

    # n_bytes = n * 8
    leaq    (%r13,%r13,3), %rdi    # rdi = n * 8  (n*8 = n + n*3? Wait: n*8 = n*8. Better: lea (r13*8). Use leaq (,%r13,8), %rdi)
    # Actually, leaq (,%r13,8), %rdi is better.
    leaq    (,%r13,8), %rdi        # rdi = n_bytes

    # n2 = n * n, n2_bytes = n2 * 8
    movq    %r13, %rbx
    imulq   %r13, %rbx             # rbx = n2
    leaq    (%rbx,%rbx,3), %rbp    # rbp = n2 * 8? No: n2*8 = n2*8. leaq (,%rbx,8), %rbp
    leaq    (,%rbx,8), %rbp        # rbp = n2_bytes

    # n_minus_2 = n - 2, n_minus_5 = n - 5
    leaq    -2(%r13), %rax
    movq    %rax, (%rsp)           # [rsp] = n_minus_2
    leaq    -5(%r13), %rax
    movq    %rax, 8(%rsp)          # [rsp+8] = n_minus_5

    # Load vector constants
    vmovupd const6_vec(%rip), %ymm4
    vmovupd const0_125_vec(%rip), %ymm5

    # Load scalar constants into xmm6, xmm7
    movsd   const6_scalar(%rip), %xmm6
    movsd   const0_125_scalar(%rip), %xmm7

    # src = A, dst = B
    movq    %r14, %r8              # r8 = src
    movq    %r15, %r9              # r9 = dst

    # Keep n_minus_2 in rbx for loop bounds
    movq    (%rsp), %rbx           # rbx = n_minus_2

# Main loop over half-steps (each half-step does src->dst then swap)
half_step_loop:
    testq   %r12, %r12
    jz      end_half_steps

    # Preserve src and dst across inner loops
    pushq   %r8
    pushq   %r9
    # Stack now: [rsp]=dst, [rsp+8]=src, [rsp+16]=n_minus_2, [rsp+24]=n_minus_5, ...

    movq    $1, %r10               # i = 1

i_loop:
    cmpq    %rbx, %r10
    jg      end_i_loop

    # Load src and dst from stack
    movq    8(%rsp), %r14          # src
    movq    (%rsp), %r15           # dst

    # Compute plane pointers for current i
    movq    %r10, %rax
    imulq   %rbp, %rax             # rax = i * n2_bytes

    leaq    (%r14,%rax), %rdx      # rdx = plane_i (src + i*n2_bytes)
    leaq    (%rdx,%rbp), %rsi      # rsi = plane_ip1 (plane_i + n2_bytes)
    leaq    (%rdx,-%rbp), %rcx     # rcx = plane_im1 (plane_i - n2_bytes)
    leaq    (%r15,%rax), %r8       # r8  = dst_plane_i (dst + i*n2_bytes)

    # Convert to row pointers for j=1 (add n_bytes)
    addq    %rdi, %rcx
    addq    %rdi, %rdx
    addq    %rdi, %rsi
    addq    %rdi, %r8

    movq    $1, %r11               # j = 1

j_loop:
    cmpq    %rbx, %r11
    jg      end_j_loop

    # base_jm1 = src_row_i_j - n_bytes, base_jp1 = src_row_i_j + n_bytes
    leaq    (%rdx,%rdi), %r15      # r15 = base_jp1
    leaq    (%rdx,-%rdi), %r14     # r14 = base_jm1

    # Load n_minus_5 for vector loop bound
    movq    24(%rsp), %r9          # r9 = n_minus_5

    # Vector loop (k_base = 1, 5, 9, ... while k_base <= n_minus_5)
    movq    $1, %rax
k_vector_loop:
    cmpq    %r9, %rax
    jg      k_scalar_loop

    # AVX computation for 4 doubles
    vmovupd (%rcx,%rax,8), %ymm0           # v_im1
    vaddpd  (%rsi,%rax,8), %ymm0, %ymm0    # + v_ip1
    vaddpd  (%r14,%rax,8), %ymm0, %ymm0    # + v_jm1
    vaddpd  (%r15,%rax,8), %ymm0, %ymm0    # + v_jp1
    vaddpd  -8(%rdx,%rax,8), %ymm0, %ymm0  # + v_km1
    vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0   # + v_kp1
    vmovupd (%rdx,%rax,8), %ymm1           # v_k
    vmulpd  %ymm4, %ymm1, %ymm1            # 6*v_k
    vsubpd  %ymm1, %ymm0, %ymm0            # sum - 6*v_k
    vmulpd  %ymm5, %ymm0, %ymm0            # *0.125
    vaddpd  %ymm1, %ymm0, %ymm0            # + v_k
    vmovupd %ymm0, (%r8,%rax,8)            # store

    addq    $4, %rax
    jmp     k_vector_loop

# Scalar remainder loop (k from rax to n_minus_2)
k_scalar_loop:
    cmpq    %rbx, %rax
    jg      end_k_loop

    movsd   (%rcx,%rax,8), %xmm0
    addsd   (%rsi,%rax,8), %xmm0
    addsd   (%r14,%rax,8), %xmm0
    addsd   (%r15,%rax,8), %xmm0
    addsd   -8(%rdx,%rax,8), %xmm0
    addsd   8(%rdx,%rax,8), %xmm0
    movsd   (%rdx,%rax,8), %xmm1
    mulsd   %xmm6, %xmm1                   # 6.0
    subsd   %xmm1, %xmm0
    mulsd   %xmm7, %xmm0                   # 0.125
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r8,%rax,8)

    incq    %rax
    jmp     k_scalar_loop

end_k_loop:
    # Advance row pointers for next j (add n_bytes)
    addq    %rdi, %rcx
    addq    %rdi, %rdx
    addq    %rdi, %rsi
    addq    %rdi, %r8
    incq    %r11
    jmp     j_loop

end_j_loop:
    incq    %r10
    jmp     i_loop

end_i_loop:
    # Restore src and dst
    popq    %r9
    popq    %r8
    # Swap src and dst
    movq    %r8, %r10
    movq    %r9, %r8
    movq    %r10, %r9
    decq    %r12
    jmp     half_step_loop

end_half_steps:
    # Epilogue
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size heat3d, .-heat3d
