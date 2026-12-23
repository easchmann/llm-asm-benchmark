/*
 * mvt: x1 += A * y_1, x2 += A^T * y_2
 *
 * Arguments (System V AMD64 ABI):
 *   rdi: n (long)
 *   rsi: x1 (double*)
 *   rdx: x2 (double*)
 *   rcx: y_1 (const double*)
 *   r8:  y_2 (const double*)
 *   r9:  A (const double*) - n x n row-major
 */

    .text
    .globl mvt
    .type mvt, @function

mvt:
    push rbp
    mov  rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov  r14, rdi       # n
    mov  r15, rsi       # x1
    mov  r13, rdx       # x2
    mov  r12, rcx       # y_1
    mov  r11, r8        # y_2
    mov  r10, r9        # A

    # Check if n == 0
    test r14, r14
    je   done

    # Precompute n/4 and n%4
    mov  rax, r14
    shr  rax, 2         # rax = n/4
    mov  rbx, rax       # rbx = n/4
    mov  rax, r14
    and  rax, 3         # rax = n%4
    mov  r12, rax       # Wait, r12 is y_1. Let me use rbp for n%4.
    # Actually rbp is saved, so I can use it.
    mov  rbp, rax       # rbp = n%4

    # =========================================================
    # Part 1: x1[i] += sum_j A[i][j] * y_1[j]  for i = 0..n-1
    # =========================================================

    xor  rax, rax       # i = 0
p1_outer:
    cmp  rax, r14
    jge  p1_done

    # row_ptr = A + i*n*8
    mov  r9, rax
    imul r9, r14
    shl  r9, 3
    lea  r9, [r10, r9]  # r9 = A + i*n*8

    # Initialize accumulators
    vxorpd ymm2, ymm2, ymm2   # vector accumulator
    vxorpd xmm3, xmm3, xmm3   # scalar accumulator

    # Vector inner loop
    mov  rcx, rbx       # iterations = n/4
    jz   p1_vec_done
    lea  r8,  [r9]      # r8 = A row ptr
    lea  r11, [r12]     # r11 = y_1 ptr (r12 is y_1 base)
p1_vec_loop:
    vmovupd ymm0, [r8]
    vmovupd ymm1, [r11]
    vfmadd231pd ymm2, ymm0, ymm1
    add  r8, 32
    add  r11, 32
    dec  rcx
    jnz  p1_vec_loop
p1_vec_done:

    # Scalar tail
    mov  rcx, rbp       # remainder count
    jz   p1_scalar_done
p1_scalar_loop:
    vmovsd xmm0, [r8]
    vmovsd xmm1, [r11]
    vmulsd xmm0, xmm0, xmm1
    vaddsd xmm3, xmm3, xmm0
    add  r8, 8
    add  r11, 8
    dec  rcx
    jnz  p1_scalar_loop
p1_scalar_done:

    # hsum ymm2 -> xmm0
    vextractf128 xmm1, ymm2, 1
    vaddpd xmm0, xmm1, ymm2
    vshufpd xmm1, xmm0, xmm0, 1
    vaddpd xmm0, xmm0, xmm1
    vshufpd xmm1, xmm0, xmm0, 4
    vaddpd xmm0, xmm0, xmm1
    vaddsd xmm3, xmm3, xmm0

    # x1[i] += xmm3
    mov  r9, rax
    shl  r9, 3
    lea  r9, [r15, r9]  # r9 = x1 + i*8
    vmovsd xmm0, [r9]
    vaddsd xmm3, xmm3, xmm0
    vmovsd [r9], xmm3

    inc  rax
    jmp  p1_outer
p1_done:

    # =========================================================
    # Part 2: x2[i] += sum_j A[j][i] * y_2[j]
    # Swapped loops: for j in 0..n-1, for i in 0..n-1: x2[i] += y_2[j]*A[j][i]
    # =========================================================

    xor  rax, rax       # j = 0
p2_outer:
    cmp  rax, r14
    jge  p2_done

    # row_ptr = A + j*n*8
    mov  r9, rax
    imul r9, r14
    shl  r9, 3
    lea  r9, [r10, r9]  # r9 = A + j*n*8

    # Load y_2[j] and broadcast
    mov  r8, r11
    mov  rcx, rax
    shl  rcx, 3
    lea  rcx, [r8, rcx]  # rcx = y_2 + j*8
    vbroadcastsd ymm0, [rcx]  # ymm0 = y_2[j] broadcast

    # Vector inner loop over i
    mov  rcx, rbx       # n/4 iterations
    jz   p2_vec_done
    lea  r8,  [r9]      # r8 = A row j ptr
    lea  rdx, [r13]     # rdx = x2 base (r13 is x2)
p2_vec_loop:
    vmovupd ymm1, [r8]       # A[j][i..i+3]
    vmovupd ymm2, [rdx]      # x2[i..i+3]
    vfmadd231pd ymm2, ymm1, ymm0  # x2 += A[j][i..] * y_2[j]
    vmovupd [rdx], ymm2      # store back
    add  r8, 32
    add  rdx, 32
    dec  rcx
    jnz  p2_vec_loop
p2_vec_done:

    # Scalar tail
    mov  rcx, rbp       # n%4
    jz   p2_scalar_done
p2_scalar_loop:
    vmovsd xmm1, [r8]       # A[j][i]
    vmulsd xmm1, xmm1, xmm0 # Wait, xmm0 is not y_2[j] scalar. ymm0 is broadcast.
    # I need the scalar value. Let me extract it or reload.
    # Actually, I can use the lower 64 bits of ymm0? No, vmovsd from memory is easier.
    # But I already have rcx pointing to y_2[j].
    vmovsd xmm1, [r8]
    vmovsd xmm2, [rcx]  # y_2[j]
    vmulsd xmm1, xmm1, xmm2
    vmovsd xmm2, [rdx]
    vaddsd xmm2, xmm2, xmm1
    vmovsd [rdx], xmm2
    add  r8, 8
    add  rdx, 8
    dec  rcx
    jnz  p2_scalar_loop
p2_scalar_done:

    inc  rax
    jmp  p2_outer
p2_done:

    vzeroupper
done:
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    pop  rbp
    ret
    .size mvt, .-mvt

    .section .note.GNU-stack,"",@progbits
