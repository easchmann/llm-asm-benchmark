.section .rodata
.align 32
const_0_125:
    .double 0.125
const_0_25:
    .double 0.25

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

    # Load constants into YMM registers (broadcast to all lanes)
    vbroadcastsd  const_0_125(%rip), %ymm12
    vbroadcastsd  const_0_25(%rip),  %ymm13

    # Initialize callee-saved registers from arguments
    mov     %rdi, %r15            # tsteps
    shl     $1, %r15              # half_steps = 2 * tsteps
    mov     %rsi, %r14            # n
    mov     %rdx, %r12            # src_base (A)
    mov     %rcx, %rbx            # dst_base (B)

    # Compute n_sq = n * n
    mov     %r14, %rax
    imul    %r14, %rax
    mov     %rax, %r13            # n_sq

    # Precompute negative strides (constant throughout)
    mov     %r13, %r10
    neg     %r10                  # %r10 = -n_sq
    mov     %r14, %r11
    neg     %r11                  # %r11 = -n

.half_step_loop:
    # Compute n_sq_plus_n = n_sq + n
    mov     %r13, %r8
    add     %r14, %r8             # %r8 = n_sq + n

    # Initialize i_plane pointers for current half-step
    lea     (%r12,%r8), %rsi      # i_plane_src = src_base + n_sq + n
    lea     (%rbx,%r8), %rdi      # i_plane_dst = dst_base + n_sq + n

    # i_counter = n - 2
    mov     %r14, %rcx
    sub     $2, %rcx

.i_loop:
    push    %rcx                    # save i_counter

    # row_src = i_plane_src + n, row_dst = i_plane_dst + n
    lea     (%rsi,%r14), %r8
    lea     (%rdi,%r14), %r9

    # j_counter = n - 2
    mov     %r14, %rbp
    sub     $2, %rbp

.j_loop:
    # Compute vector iteration count and remainder
    mov     %r14d, %eax
    sub     $2, %eax                # eax = n - 2
    mov     %eax, %ecx
    shr     $2, %ecx                # ecx = vec_count
    and     $3, %eax                # eax = rem_count
    mov     %eax, -8(%rsp)          # store rem_count in red zone

    test    %ecx, %ecx
    jz      .scalar_init

    # Initialize vector pointers
    lea     8(%r8), %rax            # src_ptr = row_src + 8 (k=1)
    lea     8(%r9), %rdx            # dst_ptr = row_dst + 8

.vector_loop:
    vmovupd (%rax), %ymm0                       # center
    vmovupd (%rax,%r13), %ymm1                  # ip1
    vmovupd (%rax,%r10), %ymm2                  # im1
    vmovupd (%rax,%r14), %ymm3                  # jp1
    vmovupd (%rax,%r11), %ymm4                  # jm1
    vmovupd -8(%rax), %ymm5                     # km1
    vmovupd 8(%rax), %ymm6                      # kp1

    vaddpd  %ymm1, %ymm2, %ymm7
    vaddpd  %ymm3, %ymm7, %ymm7
    vaddpd  %ymm4, %ymm7, %ymm7
    vaddpd  %ymm5, %ymm7, %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7                 # sum of six neighbors

    vmulpd  %ymm12, %ymm7, %ymm7                # * 0.125
    vmulpd  %ymm13, %ymm0, %ymm0                # center * 0.25
    vaddpd  %ymm7, %ymm0, %ymm0                 # result

    vmovupd %ymm0, (%rdx)

    add     $32, %rax
    add     $32, %rdx
    dec     %ecx
    jnz     .vector_loop
    jmp     .scalar_loop

.scalar_init:
    lea     8(%r8), %rax
    lea     8(%r9), %rdx

.scalar_loop:
    mov     -8(%rsp), %ecx
    test    %ecx, %ecx
    jz      .end_k_loop

.scalar_loop_body:
    vmovsd  (%rax), %xmm0
    vmovsd  (%rax,%r13), %xmm1
    vmovsd  (%rax,%r10), %xmm2
    vmovsd  (%rax,%r14), %xmm3
    vmovsd  (%rax,%r11), %xmm4
    vmovsd  -8(%rax), %xmm5
    vmovsd  8(%rax), %xmm6

    vaddsd  %xmm1, %xmm2, %xmm7
    vaddsd  %xmm3, %xmm7, %xmm7
    vaddsd  %xmm4, %xmm7, %xmm7
    vaddsd  %xmm5, %xmm7, %xmm7
    vaddsd  %xmm6, %xmm7, %xmm7

    vmulsd  %xmm12, %xmm7, %xmm7
    vmulsd  %xmm13, %xmm0, %xmm0
    vaddsd  %xmm7, %xmm0, %xmm0

    vmovsd  %xmm0, (%rdx)

    add     $8, %rax
    add     $8, %rdx
    dec     %ecx
    jnz     .scalar_loop_body

.end_k_loop:
    # Next j
    add     %r14, %r8
    add     %r14, %r9
    dec     %rbp
    jnz     .j_loop

    # End of j loop, restore i_counter
    pop     %rcx
    # Next i
    add     %r13, %rsi
    add     %r13, %rdi
    dec     %rcx
    jnz     .i_loop

    # Swap src_base and dst_base for next half-step
    xchg    %r12, %rbx
    dec     %r15
    jnz     .half_step_loop

    # Epilogue
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size heat3d, .-heat3d
