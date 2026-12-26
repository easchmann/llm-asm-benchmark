    .text
    .globl jacobi1d
    .type jacobi1d, @function

    .section .rodata
    .align 32
.Lconst3:
    .long 0x40080000
    .long 0x40080000
    .long 0x40080000
    .long 0x40080000

    .text

jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Convert to half-steps: 2 * tsteps
    shl rdi, 1

    # r8 = 1 + ((n-2) & -4)
    mov rax, rsi
    dec rax
    dec rax
    and rax, -4
    add rax, 1
    mov r8, rax

    # r9 = n - 1
    lea r9, [rsi - 1]

    # Load 3.0 into ymm2
    vmovapd ymm2, .Lconst3(%rip)

    # Main loop over half-steps
.Lhalf_step:
    cmp rdi, 0
    jle .Ldone

    # Vector part: i from 1 while i < r8, step 4
    mov rax, 1
.Lvec_loop:
    cmp rax, r8
    jge .Lscalar_part

    # rax = i
    # Compute 8*i
    mov r11, rax
    shl r11, 3

    # Addresses
    lea r12, [rdx + r11 - 8]
    lea r13, [rdx + r11]
    lea r14, [rdx + r11 + 8]
    lea r15, [rcx + r11]

    vmovupd ymm0, (r12)
    vmovupd ymm1, (r13)
    vmovupd ymm3, (r14)

    vaddpd ymm0, ymm0, ymm1
    vaddpd ymm0, ymm0, ymm3
    vdivpd ymm0, ymm0, ymm2

    vmovupd (r15), ymm0

    add rax, 4
    jmp .Lvec_loop

.Lscalar_part:
    # rax = first index not handled by vector
.Lscalar_loop:
    cmp rax, r9
    jge .Lswap

    mov r11, rax
    shl r11, 3

    lea r12, [rdx + r11 - 8]
    lea r13, [rdx + r11]
    lea r14, [rdx + r11 + 8]
    lea r15, [rcx + r11]

    movsd xmm0, (r12)
    movsd xmm1, (r13)
    addsd xmm0, xmm1
    movsd xmm1, (r14)
    addsd xmm0, xmm1

    movsd xmm1, .Lconst3(%rip)
    divsd xmm0, xmm1

    movsd (r15), xmm0

    inc rax
    jmp .Lscalar_loop

.Lswap:
    xchg rdx, rcx
    dec rdi
    jmp .Lhalf_step

.Ldone:
    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
