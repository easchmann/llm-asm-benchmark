    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %r10
    push    %r11
    sub     $16, %rsp

    # Inputs: rdi = tsteps, rsi = n, rdx = A, rcx = B
    mov     %rsi, %r12        # r12 = n
    mov     %rdx, %r13        # r13 = current source
    mov     %rcx, %r14        # r14 = current destination

    # Number of half-steps = 2 * tsteps
    mov     %rdi, %r15
    shl     $1, %r15

    # bytes per row = n * 8
    mov     %r12, %rax
    shl     $3, %rax
    mov     %rax, %r10        # r10 = bytes per row (n*8)

    # Row loop bound: i from 1 to n-2, so i < n-1
    # Let r11 = n - 1
    mov     %r12, %r11
    dec     %r11

    # 0.2 broadcast into ymm15
    vbroadcastsd .Lc0_2(%rip), %ymm15

.Lhalfstep_loop:
    # r13 = source base, r14 = destination base
    # r10 = bytes per row
    # r11 = n - 1

    mov     $1, %r8           # row index i

.Lrow_loop:
    cmp     %r11, %r8
    jge     .Lrow_done

    # Compute base offsets for row i
    # src_i = r13 + i * r10
    # dst_i = r14 + i * r10
    mov     %r8, %r9
    imul    %r10, %r9         # r9 = i * (n*8)

    lea     (%r13, %r9), %rbx  # rbx = &src[i][0]
    lea     (%r14, %r9), %r15  # r15 = &dst[i][0]

    # Now process row i, columns j = 1 to n-2
    mov     $1, %r9           # column index j

    # Vector part: process 4 doubles at a time
    # Valid while j + 3 <= n - 2, i.e., j <= n - 5
    # n - 5 = (n - 1) - 4 = r11 - 4

.Lvec_loop:
    mov     %r9, %r13
    add     $3, %r13
    cmp     %r11, %r13
    jge     .Lvec_done

    # Byte offset for column j
    mov     %r9, %r13
    shl     $3, %r13          # r13 = j * 8

    # Load 5 values for each of 4 columns (j, j+1, j+2, j+3)
    # Center: src[i][j..j+3]
    lea     (%rbx, %r13), %r14
    vmovupd (%r14), %ymm0

    # Left: src[i][j-1..j+2]
    vmovupd -8(%r14), %ymm1

    # Right: src[i][j+1..j+4]
    vmovupd 8(%r14), %ymm2

    # Prev row: src[i-1][j..j+3]
    lea     (%rbx, %r13), %r14
    sub     %r10, %r14
    vmovupd (%r14), %ymm3

    # Next row: src[i+1][j..j+3]
    lea     (%rbx, %r13), %r14
    add     %r10, %r14
    vmovupd (%r14), %ymm4

    # Sum: center + left + right + prev + next
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0

    # Multiply by 0.2
    vmulpd  %ymm15, %ymm0, %ymm0

    # Store to dst[i][j..j+3]
    lea     (%r15, %r13), %r14
    vmovupd %ymm0, (%r14)

    add     $4, %r9
    jmp     .Lvec_loop

.Lvec_done:
    # Scalar part: j from current to n-2
.Lscalar_loop:
    cmp     %r11, %r9
    jge     .Lscalar_done

    # Byte offset for column j
    mov     %r9, %r13
    shl     $3, %r13          # r13 = j * 8

    # Center: src[i][j]
    lea     (%rbx, %r13), %r14
    vmovsd  (%r14), %xmm0

    # Left: src[i][j-1]
    vmovsd  -8(%r14), %xmm1

    # Right: src[i][j+1]
    vmovsd  8(%r14), %xmm2

    # Prev: src[i-1][j]
    lea     (%rbx, %r13), %r14
    sub     %r10, %r14
    vmovsd  (%r14), %xmm3

    # Next: src[i+1][j]
    lea     (%rbx, %r13), %r14
    add     %r10, %r14
    vmovsd  (%r14), %xmm4

    # Sum
    vaddpd  %xmm1, %xmm0, %xmm0
    vaddpd  %xmm2, %xmm0, %xmm0
    vaddpd  %xmm3, %xmm0, %xmm0
    vaddpd  %xmm4, %xmm0, %xmm0

    # Multiply by 0.2
    vmulpd  %xmm15, %xmm0, %xmm0

    # Store to dst[i][j]
    lea     (%r15, %r13), %r14
    vmovsd  %xmm0, (%r14)

    add     $1, %r9
    jmp     .Lscalar_loop

.Lscalar_done:
    add     $1, %r8
    jmp     .Lrow_loop

.Lrow_done:
    # Swap source and destination
    xchg    %r13, %r14

    dec     %r15
    jnz     .Lhalfstep_loop

    add     $16, %rsp
    pop     %r11
    pop     %r10
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    vzeroupper
    ret
    .size jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.Lc0_2:
    .double 0.2
