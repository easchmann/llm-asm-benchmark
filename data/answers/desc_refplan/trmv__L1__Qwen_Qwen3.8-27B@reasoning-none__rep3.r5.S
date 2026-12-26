    .text
    .globl trmv
    .type trmv, @function

trmv:
    # System V: rdi = n, rsi = L, rdx = x, rcx = y
    # Caller-saved registers: rax, rcx, rdx, rsi, rdi, r8-r11

    mov     r8, rdi              # r8 = n
    xor     r9, r9               # r9 = i = 0
    mov     r10, rsi             # r10 = pointer to current row of L
    mov     r11, rdi             # r11 = n
    shl     r11, 3               # r11 = 8*n (row stride in bytes)

row_loop:
    # i = r9
    # Row pointer for L: r10

    # Clear accumulator
    vxorpd  ymm0, ymm0, ymm0

    # r12 = number of elements in this row = i + 1
    lea     r12, [r9 + 1]

    # r13 = count for vector part (multiple of 4, at most r12)
    mov     r13, r12
    and     r13, ~3

    # r14 = index j for vector loop
    xor     r14, r14

    # Vector loop: process 4 doubles at a time
vec_loop:
    cmp     r14, r13
    jae     vec_done

    # Load L[i*n + r14 .. r14+3]
    mov     r15, r14
    shl     r15, 3
    add     r15, r10
    vmovupd ymm1, [r15]

    # Load x[r14 .. r14+3]
    mov     r16, r14
    shl     r16, 3
    add     r16, rdx
    vmovupd ymm2, [r16]

    # Multiply and add to accumulator
    vmulpd  ymm1, ymm1, ymm2
    vaddpd  ymm0, ymm0, ymm1

    add     r14, 4
    jmp     vec_loop

vec_done:
    # Reduce ymm0 to a single value
    # ymm0 = [a0, a1, a2, a3]
    vextractf128 xmm1, ymm0, 1
    vaddpd     xmm1, xmm0, xmm1  # xmm1 = [a0+a2, a1+a3]

    # Add the two elements of xmm1
    unpckhpd xmm2, xmm1, xmm1    # xmm2 = [b1, b1]
    vaddpd   xmm0, xmm1, xmm2    # xmm0 = [b0+b1, b0+b1]

    # Extract to scalar
    vextractf128 xmm1, xmm0, 0

    # Scalar loop for remaining elements: j = r14 to r12-1
    cmp     r14, r12
    je      scalar_done

scalar_loop:
    # Load L[i*n + r14]
    mov     r15, r14
    shl     r15, 3
    add     r15, r10
    vmovsd  xmm2, [r15]

    # Load x[r14]
    mov     r16, r14
    shl     r16, 3
    add     r16, rdx
    vmovsd  xmm3, [r16]

    # Multiply and add
    vmulsd  xmm2, xmm2, xmm3
    vaddsd  xmm1, xmm1, xmm2

    inc     r14
    cmp     r14, r12
    jl      scalar_loop

scalar_done:
    # Store y[i] = xmm1
    mov     r15, r9
    shl     r15, 3
    add     r15, rcx
    vmovsd  [r15], xmm1

    # Advance to next row
    inc     r9
    add     r10, r11
    cmp     r9, r8
    jl      row_loop

    vzeroupper
    ret

    .size trmv, .-trmv
