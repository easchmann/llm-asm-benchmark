	.text
	.globl	jacobi1d
	.type	jacobi1d, @function
	.align 16

# System V x86-64 calling convention:
#   rdi = tsteps (long)
#   rsi = n (long)
#   rdx = A (double*)
#   rcx = B (double*)

jacobi1d:
    push    rbp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15

    mov     rbx, rsi        # rbx = n
    mov     r12, rdi        # r12 = tsteps
    mov     r13, rdx        # r13 = A
    mov     r14, rcx        # r14 = B

    # tsteps loop
    test    r12, r12
    jle     .Ldone

.Ltsteps_loop:
    # Inner loop 1: compute B[i] from A
    # i goes from 1 to n-2 (inclusive)

    mov     r15, 1          # i = 1
    cmp     r15, rbx
    jge     .Lskip_inner1   # if 1 >= n, skip

.Linner1_loop:
    # Compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    # A is in r13, B is in r14

    # A[i-1] is at r13 + (r15-1)*8
    mov     rax, r15
    sub     rax, 1
    shl     rax, 3
    add     rax, r13
    movsd   xmm0, [rax]

    # A[i] is at r13 + r15*8
    mov     rax, r15
    shl     rax, 3
    add     rax, r13
    movsd   xmm1, [rax]

    # A[i+1] is at r13 + (r15+1)*8
    mov     rax, r15
    add     rax, 1
    shl     rax, 3
    add     rax, r13
    movsd   xmm2, [rax]

    # Sum: xmm0 = A[i-1] + A[i] + A[i+1]
    addsd   xmm0, xmm1
    addsd   xmm0, xmm2

    # Divide by 3: multiply by 1/3
    # 1.0/3.0 = 0x3FD5555555555555
    movabs  rax, 0x3FD5555555555555
    movq    xmm3, rax
    mulsd   xmm0, xmm3

    # Store into B[i]: r14 + r15*8
    mov     rax, r15
    shl     rax, 3
    add     rax, r14
    movsd   [rax], xmm0

    inc     r15
    cmp     r15, rbx
    jl      .Linner1_loop

.Lskip_inner1:
    # Inner loop 2: compute A[i] from B
    mov     r15, 1
    cmp     r15, rbx
    jge     .Lskip_inner2

.Linner2_loop:
    # Compute A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    # B is in r14, A is in r13

    # B[i-1] is at r14 + (r15-1)*8
    mov     rax, r15
    sub     rax, 1
    shl     rax, 3
    add     rax, r14
    movsd   xmm0, [rax]

    # B[i] is at r14 + r15*8
    mov     rax, r15
    shl     rax, 3
    add     rax, r14
    movsd   xmm1, [rax]

    # B[i+1] is at r14 + (r15+1)*8
    mov     rax, r15
    add     rax, 1
    shl     rax, 3
    add     rax, r14
    movsd   xmm2, [rax]

    addsd   xmm0, xmm1
    addsd   xmm0, xmm2

    movabs  rax, 0x3FD5555555555555
    movq    xmm3, rax
    mulsd   xmm0, xmm3

    # Store into A[i]: r13 + r15*8
    mov     rax, r15
    shl     rax, 3
    add     rax, r13
    movsd   [rax], xmm0

    inc     r15
    cmp     r15, rbx
    jl      .Linner2_loop

.Lskip_inner2:
    dec     r12
    test    r12, r12
    jnz     .Ltsteps_loop

.Ldone:
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret

.size	jacobi1d, .-jacobi1d
