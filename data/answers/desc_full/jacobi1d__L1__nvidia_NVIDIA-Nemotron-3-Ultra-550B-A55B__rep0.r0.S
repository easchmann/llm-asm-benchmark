.section .rodata
.align 8
.LC0:
    .double 0.3333333333333333   # 1.0/3.0

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Load constant 1/3 into ymm3 (broadcast to all 4 lanes)
    vbroadcastsd ymm3, .LC0(%rip)

    # Save arguments into caller-saved registers
    mov r10, rdi        # tsteps
    mov r11, rsi        # n
    mov r8, rdx         # A
    mov r9, rcx         # B

    test r10, r10
    jle .Lend

.Louter:
    # ---------------------------------------------------------
    # First inner loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    # ---------------------------------------------------------
    mov rax, 1                  # i = 1
    cmp r11, 5
    jl .Lscalar_B               # if n < 5, skip vectorized part
    mov rdx, r11
    sub rdx, 5                  # rdx = n-5 (last i for vectorized loop)

.Lvec_B:
    vmovupd ymm0, [r8 + rax*8 - 8]   # A[i-1] .. A[i+2]
    vmovupd ymm1, [r8 + rax*8]       # A[i]   .. A[i+3]
    vmovupd ymm2, [r8 + rax*8 + 8]   # A[i+1] .. A[i+4]
    vaddpd ymm0, ymm0, ymm1
    vaddpd ymm0, ymm0, ymm2
    vmulpd ymm0, ymm0, ymm3
    vmovupd [r9 + rax*8], ymm0       # store B[i] .. B[i+3]
    add rax, 4
    cmp rax, rdx
    jle .Lvec_B

.Lscalar_B:
    mov rdx, r11
    sub rdx, 2                  # rdx = n-2
    cmp rax, rdx
    jg .Ldone_B

.Lscalar_loop_B:
    vmovsd xmm0, [r8 + rax*8 - 8]
    vaddsd xmm0, xmm0, [r8 + rax*8]
    vaddsd xmm0, xmm0, [r8 + rax*8 + 8]
    vmulsd xmm0, xmm0, xmm3
    vmovsd [r9 + rax*8], xmm0
    inc rax
    cmp rax, rdx
    jle .Lscalar_loop_B

.Ldone_B:
    # ---------------------------------------------------------
    # Second inner loop: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    # ---------------------------------------------------------
    mov rax, 1
    cmp r11, 5
    jl .Lscalar_A
    mov rdx, r11
    sub rdx, 5

.Lvec_A:
    vmovupd ymm0, [r9 + rax*8 - 8]   # B[i-1] .. B[i+2]
    vmovupd ymm1, [r9 + rax*8]       # B[i]   .. B[i+3]
    vmovupd ymm2, [r9 + rax*8 + 8]   # B[i+1] .. B[i+4]
    vaddpd ymm0, ymm0, ymm1
    vaddpd ymm0, ymm0, ymm2
    vmulpd ymm0, ymm0, ymm3
    vmovupd [r8 + rax*8], ymm0       # store A[i] .. A[i+3]
    add rax, 4
    cmp rax, rdx
    jle .Lvec_A

.Lscalar_A:
    mov rdx, r11
    sub rdx, 2
    cmp rax, rdx
    jg .Ldone_A

.Lscalar_loop_A:
    vmovsd xmm0, [r9 + rax*8 - 8]
    vaddsd xmm0, xmm0, [r9 + rax*8]
    vaddsd xmm0, xmm0, [r9 + rax*8 + 8]
    vmulsd xmm0, xmm0, xmm3
    vmovsd [r8 + rax*8], xmm0
    inc rax
    cmp rax, rdx
    jle .Lscalar_loop_A

.Ldone_A:
    dec r10
    jnz .Louter

.Lend:
    vzeroupper
    ret

.size jacobi1d, .-jacobi1d
