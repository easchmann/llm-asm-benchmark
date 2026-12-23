.globl jacobi2d
.text

.align 16
jacobi2d:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r12, rdi        # tsteps
    mov r13, rsi        # n
    mov r14, rdx        # A
    mov r15, rcx        # B

    # rbx = n * 8 (row stride in bytes)
    mov rax, r13
    shl rax, 3
    mov rbx, rax

    # rbp = n - 2 (number of interior rows/cols)
    mov rbp, r13
    sub rbp, 2

    # r10 = (n-2) / 4, r11 = (n-2) % 4
    mov rax, rbp
    shr rax, 2
    mov r10, rax
    mov rax, rbp
    and rax, 3
    mov r11, rax

    # Load 0.2 constant (4x) into YMM0
    vmovupd .Lconst_02(%rip), %ymm0

    # Time step loop (countdown)
    mov r9, r12
    test r9, r9
    jz .Ldone

.Ltstep:
    # ============ Pass 1: src = A (r14), dst = B (r15) ============
    mov rax, r14
    add rax, rbx            # rax = A + stride  (mid_src, row 1)
    mov rcx, r15
    add rcx, rbx            # rcx = B + stride  (mid_dst, row 1)
    mov rsi, rbp            # row countdown = n-2

.Lrow1:
    mov rdi, rax
    add rdi, 8              # rdi = mid_src + 8  (col 1)
    mov rdx, rcx
    add rdx, 8              # rdx = mid_dst + 8
    mov r8, r10             # SIMD group counter

    test r8, r8
    jz .Lskip_simd1

.Lsimd1:
    vmovupd -rbx(%rdi), %ymm1   # src[i-1][j..j+3]
    vmovupd -8(%rdi),   %ymm2   # src[i][j-1..j+2]
    vmovupd (%rdi),     %ymm3   # src[i][j..j+3]
    vmovupd 8(%rdi),    %ymm4   # src[i][j+1..j+4]
    vmovupd rbx(%rdi),  %ymm5   # src[i+1][j..j+3]

    vaddpd %ymm1, %ymm2, %ymm6
    vaddpd %ymm3, %ymm4, %ymm7
    vaddpd %ymm6, %ymm7, %ymm1
    vaddpd %ymm5, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1

    vmovupd %ymm1, (%rdx)

    add rdi, 32
    add rdx, 32
    dec r8
    jnz .Lsimd1

.Lskip_simd1:
    # Scalar remainder
    mov r8, r11
    test r8, r8
    jz .Lskip_rem1

.Lrem1:
    movsd -rbx(%rdi), %xmm1
    movsd -8(%rdi),   %xmm2
    movsd (%rdi),     %xmm3
    movsd 8(%rdi),    %xmm4
    movsd rbx(%rdi),  %xmm5

    addsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    addsd %xmm4, %xmm3
    addsd %xmm5, %xmm3
    mulsd .Lconst_02s(%rip), %xmm3

    movsd %xmm3, (%rdx)

    add rdi, 8
    add rdx, 8
    dec r8
    jnz .Lrem1

.Lskip_rem1:
    # Advance row pointers
    add rax, rbx
    add rcx, rbx
    dec rsi
    jnz .Lrow1

    # ============ Pass 2: src = B (r15), dst = A (r14) ============
    mov rax, r15
    add rax, rbx            # rax = B + stride  (mid_src, row 1)
    mov rcx, r14
    add rcx, rbx            # rcx = A + stride  (mid_dst, row 1)
    mov rsi, rbp            # row countdown = n-2

.Lrow2:
    mov rdi, rax
    add rdi, 8
    mov rdx, rcx
    add rdx, 8
    mov r8, r10

    test r8, r8
    jz .Lskip_simd2

.Lsimd2:
    vmovupd -rbx(%rdi), %ymm1
    vmovupd -8(%rdi),   %ymm2
    vmovupd (%rdi),     %ymm3
    vmovupd 8(%rdi),    %ymm4
    vmovupd rbx(%rdi),  %ymm5

    vaddpd %ymm1, %ymm2, %ymm6
    vaddpd %ymm3, %ymm4, %ymm7
    vaddpd %ymm6, %ymm7, %ymm1
    vaddpd %ymm5, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1

    vmovupd %ymm1, (%rdx)

    add rdi, 32
    add rdx, 32
    dec r8
    jnz .Lsimd2

.Lskip_simd2:
    mov r8, r11
    test r8, r8
    jz .Lskip_rem2

.Lrem2:
    movsd -rbx(%rdi), %xmm1
    movsd -8(%rdi),   %xmm2
    movsd (%rdi),     %xmm3
    movsd 8(%rdi),    %xmm4
    movsd rbx(%rdi),  %xmm5

    addsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    addsd %xmm4, %xmm3
    addsd %xmm5, %xmm3
    mulsd .Lconst_02s(%rip), %xmm3

    movsd %xmm3, (%rdx)

    add rdi, 8
    add rdx, 8
    dec r8
    jnz .Lrem2

.Lskip_rem2:
    add rax, rbx
    add rcx, rbx
    dec rsi
    jnz .Lrow2

    # Next timestep
    dec r9
    jnz .Ltstep

.Ldone:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.section .rodata
.align 16
.Lconst_02:
    .double 0.2, 0.2, 0.2, 0.2
.align 8
.Lconst_02s:
    .double 0.2
