.section .rodata
.align 8
.Lconst_0_2:
    .quad 0x3fc999999999999a   # 0.2 in IEEE-754 double precision

.section .text
.align 16
.globl jacobi2d
.type jacobi2d, @function

# Macro for one sweep: src base in %rsi, dst base in %rdi
.macro SWEEP
    # Initialize row pointers for i = 1
    mov     %rsi, %r8                 # src_row_im1 = src + 0*stride
    lea     (%rsi, %rbx, 1), %r9      # src_row_i   = src + 1*stride
    lea     (%rsi, %rbx, 2), %r10     # src_row_ip1 = src + 2*stride
    lea     (%rdi, %rbx, 1), %r11     # dst_row_i   = dst + 1*stride

    # max_scalar_offset = (n-2)*8
    mov     %r12, %rsi                # r12 = n
    sub     $2, %rsi
    shl     $3, %rsi                  # rsi = (n-2)*8

    # Row loop counter
    mov     %r12, %rdx
    sub     $2, %rdx                  # rdx = n-2

i_loop\@:
    # Vectorized column loop
    mov     %rbp, %rcx                # rcx = num_vectors
    test    %rcx, %rcx
    jz      scalar_loop_start\@
    mov     $8, %rax                  # byte offset for j=1

vec_loop\@:
    vmovupd (%r9, %rax), %ymm1        # center
    vmovupd -8(%r9, %rax), %ymm2      # left
    vmovupd 8(%r9, %rax), %ymm3       # right
    vmovupd (%r8, %rax), %ymm4        # up
    vmovupd (%r10, %rax), %ymm5       # down

    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1       # *0.2

    vmovupd %ymm1, (%r11, %rax)       # store

    add     $32, %rax                 # advance 4 doubles (32 bytes)
    dec     %rcx
    jnz     vec_loop\@

scalar_loop_start\@:
    cmp     %rax, %rsi
    jg      end_j_loop\@

scalar_loop\@:
    movsd   (%r9, %rax), %xmm1        # center
    movsd   -8(%r9, %rax), %xmm2      # left
    movsd   8(%r9, %rax), %xmm3       # right
    movsd   (%r8, %rax), %xmm4        # up
    movsd   (%r10, %rax), %xmm5       # down

    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    mulsd   %xmm0, %xmm1              # *0.2

    movsd   %xmm1, (%r11, %rax)

    add     $8, %rax
    cmp     %rax, %rsi
    jle     scalar_loop\@

end_j_loop\@:
    # Advance row pointers
    add     %rbx, %r8
    add     %rbx, %r9
    add     %rbx, %r10
    add     %rbx, %r11

    dec     %rdx
    jnz     i_loop\@
.endm

jacobi2d:
    # Prologue: save callee-saved registers
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Load constant 0.2 into ymm0 (broadcast to all 4 lanes)
    vpbroadcastsd .Lconst_0_2(%rip), %ymm0
    # Also keep 0.2 in xmm0 for scalar ops (low 64 bits of ymm0)
    # xmm0 is already the low lane of ymm0 after vpbroadcastsd

    # Precompute values
    mov     %rsi, %r12                # r12 = n
    mov     %rdi, %r13                # r13 = tsteps
    mov     %rdx, %r14                # r14 = A
    mov     %rcx, %r15                # r15 = B

    # rbx = n * 8 (row stride in bytes)
    mov     %r12, %rbx
    shl     $3, %rbx                  # rbx = n * 8

    # rbp = (n-2) >> 2 (num_vectors)
    mov     %r12, %rbp
    sub     $2, %rbp
    shr     $2, %rbp                  # rbp = (n-2) / 4

.Louter_loop:
    # Sweep 1: A -> B
    mov     %r14, %rsi                # src = A
    mov     %r15, %rdi                # dst = B
    SWEEP

    # Sweep 2: B -> A
    mov     %r15, %rsi                # src = B
    mov     %r14, %rdi                # dst = A
    SWEEP

    dec     %r13
    jnz     .Louter_loop

    # Epilogue: restore registers
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size jacobi2d, .-jacobi2d
