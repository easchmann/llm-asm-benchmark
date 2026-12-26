.section .rodata
.align 8
.Lconst_0_2:
    .long 0x9999999a   # low 32 bits of 0.2
    .long 0x3fc99999   # high 32 bits of 0.2

.section .text
.align 16
.globl jacobi2d
.type jacobi2d, @function

# Macro for one sweep: src in rsi, dst in rdi
.macro SWEEP
    # Initialize row pointers for i = 1
    mov     r8, rsi                 # src_row_im1 = src + 0*stride
    lea     r9, (rsi, rbx)          # src_row_i   = src + 1*stride
    lea     r10, (rsi, rbx, 2)      # src_row_ip1 = src + 2*stride
    lea     r11, (rdi, rbx)         # dst_row_i   = dst + 1*stride

    # max_scalar_offset = (n-2)*8
    mov     rsi, r12                # r12 = n
    sub     rsi, 2
    shl     rsi, 3                  # rsi = (n-2)*8

    # Row loop counter
    mov     rdx, r12
    sub     rdx, 2                  # rdx = n-2

\@i_loop:
    # Vectorized column loop
    mov     rcx, rbp                # rcx = num_vectors
    test    rcx, rcx
    jz      \@scalar_loop_start
    mov     rax, 8                  # byte offset for j=1

\@vec_loop:
    vmovupd ymm1, (rax, r9)         # center
    vmovupd ymm2, -8(rax, r9)       # left
    vmovupd ymm3, 8(rax, r9)        # right
    vmovupd ymm4, (rax, r8)         # up
    vmovupd ymm5, (rax, r10)        # down

    vaddpd  ymm1, ymm1, ymm2
    vaddpd  ymm1, ymm1, ymm3
    vaddpd  ymm1, ymm1, ymm4
    vaddpd  ymm1, ymm1, ymm5
    vmulpd  ymm1, ymm1, ymm0        # *0.2

    vmovupd (rax, r11), ymm1        # store

    add     rax, 32                 # advance 4 doubles
    dec     rcx
    jnz     \@vec_loop

\@scalar_loop_start:
    cmp     rax, rsi
    jg      \@end_j_loop

\@scalar_loop:
    movsd   xmm1, (rax, r9)         # center
    movsd   xmm2, -8(rax, r9)       # left
    movsd   xmm3, 8(rax, r9)        # right
    movsd   xmm4, (rax, r8)         # up
    movsd   xmm5, (rax, r10)        # down

    addsd   xmm1, xmm2
    addsd   xmm1, xmm3
    addsd   xmm1, xmm4
    addsd   xmm1, xmm5
    mulsd   xmm1, xmm0              # *0.2

    movsd   (rax, r11), xmm1

    add     rax, 8
    cmp     rax, rsi
    jle     \@scalar_loop

\@end_j_loop:
    # Advance row pointers
    add     r8, rbx
    add     r9, rbx
    add     r10, rbx
    add     r11, rbx

    dec     rdx
    jnz     \@i_loop
.endm

jacobi2d:
    # Prologue: save callee-saved registers
    push    rbx
    push    rbp
    push    r12
    push    r13
    push    r14
    push    r15

    # Load constant 0.2 into xmm0 and broadcast to ymm0
    vmovsd  xmm0, .Lconst_0_2(%rip)
    vpbroadcastsd ymm0, xmm0

    # Precompute values
    mov     r12, rsi                # r12 = n
    mov     r13, rdi                # r13 = tsteps
    mov     r14, rdx                # r14 = A
    mov     r15, rcx                # r15 = B

    # rbx = n * 8 (row stride in bytes)
    lea     rbx, (r12, r12, 3)      # rbx = n * 4? Wait: n*8 = n*4*2? Let's do shift.
    shl     rbx, 3                  # rbx = n * 8

    # rbp = (n-2) >> 2 (num_vectors)
    mov     rbp, r12
    sub     rbp, 2
    shr     rbp, 2

\@outer_loop:
    # Sweep 1: A -> B
    mov     rsi, r14                # src = A
    mov     rdi, r15                # dst = B
    SWEEP

    # Sweep 2: B -> A
    mov     rsi, r15                # src = B
    mov     rdi, r14                # dst = A
    SWEEP

    dec     r13
    jnz     \@outer_loop

    # Epilogue: restore registers
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbp
    pop     rbx
    ret

.size jacobi2d, .-jacobi2d
