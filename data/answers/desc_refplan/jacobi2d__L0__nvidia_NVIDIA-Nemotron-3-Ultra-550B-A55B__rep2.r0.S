.section .rodata
.align 32
.LC0:
    .double 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    push rbx
    push r12
    push r13

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    shl rdi, 1                 # rdi = 2 * tsteps (half-steps)

    # rax = 1 + ((n-2) & -4)  (exclusive upper bound for vector loop)
    mov rax, rsi
    sub rax, 2
    and rax, -4
    add rax, 1

    # r13 = n - 1  (exclusive upper bound for scalar loop)
    mov r13, rsi
    dec r13

    # ymm15 = broadcast 0.2
    vbroadcastsd ymm15, .LC0(%rip)

.Lhalf_step_loop:
    # Set up row pointers for first interior row (i=1)
    lea r10, [rdx + rsi*8]     # source row 1
    mov rbx, rdx               # source row 0
    lea r12, [rdx + rsi*16]    # source row 2
    lea r11, [rcx + rsi*8]     # dest row 1

    mov r8, 1                  # row index i = 1

.Lrow_loop:
    mov r9, 1                  # column index j = 1

.Lvector_loop:
    cmp r9, rax
    jge .Lscalar_loop

    # Vector body: process 4 doubles (j, j+1, j+2, j+3)
    vmovupd ymm0, [r10 + r9*8]           # center
    vaddpd ymm0, ymm0, [r10 + r9*8 - 8]  # left
    vaddpd ymm0, ymm0, [r10 + r9*8 + 8]  # right
    vaddpd ymm0, ymm0, [r12 + r9*8]      # down
    vaddpd ymm0, ymm0, [rbx + r9*8]      # up
    vmulpd ymm0, ymm0, ymm15             # *0.2
    vmovupd [r11 + r9*8], ymm0           # store

    add r9, 4
    jmp .Lvector_loop

.Lscalar_loop:
    cmp r9, r13
    jge .Lrow_advance

    # Scalar body: process one double
    vmovsd xmm0, [r10 + r9*8]            # center
    vaddsd xmm0, xmm0, [r10 + r9*8 - 8]  # left
    vaddsd xmm0, xmm0, [r10 + r9*8 + 8]  # right
    vaddsd xmm0, xmm0, [r12 + r9*8]      # down
    vaddsd xmm0, xmm0, [rbx + r9*8]      # up
    vmulsd xmm0, xmm0, xmm15             # *0.2 (xmm15 = low 64 bits of ymm15)
    vmovsd [r11 + r9*8], xmm0

    inc r9
    jmp .Lscalar_loop

.Lrow_advance:
    # Advance all four row pointers by n*8 bytes
    lea r10, [r10 + rsi*8]
    lea rbx, [rbx + rsi*8]
    lea r12, [r12 + rsi*8]
    lea r11, [r11 + rsi*8]

    inc r8
    cmp r8, r13
    jl .Lrow_loop

    # Swap source and destination matrices
    xchg rdx, rcx

    dec rdi
    jnz .Lhalf_step_loop

    pop r13
    pop r12
    pop rbx
    vzeroupper
    ret

.size jacobi2d, .-jacobi2d
