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
    push r11
    push r10

    mov  r14, rdi       # n
    mov  r15, rsi       # x1
    mov  r13, rdx       # x2
    mov  r12, rcx       # y_1
    mov  r11, r8        # y_2
    mov  r10, r9        # A

    # Check if n == 0 (though problem says n >= 1)
    test r14, r14
    je   done

    # Precompute n/4 and n%4
    mov  rax, r14
    mov  rbx, rax
    shr  rax, 2         # rax = n/4
    mov  rcx, rax       # save n/4 for use in loops
    mov  rbx, rcx       # rbx = n/4
    mov  rax, r14
    and  rax, 3         # rax = n%4
    mov  r15, rax       # temporarily store n%4 in r15? No, r15 is x1.
    # Let's use a different register for n%4 or recompute/keep in memory?
    # Better: compute once and keep in a register we won't need to clobber.
    # We have rbp as frame pointer. We can use r15 for x1 base, but we need n%4.
    # Let's store n%4 in a variable on stack? Or just recompute?
    # Recomputing is cheap. Or use r12? No, r12 is y_1.
    # Let's just use rax for n%4 temporarily and then store it where needed or recompute.
    # Actually, we can keep n%4 in a register. Let's use r11? No, r11 is y_2.
    # Let's use the stack? Or just recompute inside the loop?
    # n%4 is constant. Let's store it in a local variable on the stack to be safe.
    sub  rsp, 8
    mov  [rbp - 8], rax  # store n%4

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
    mov  rcx, [rbp - 8] # load n%4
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
    mov  rcx, [rbp - 8] # load n%4
    jz   p2_scalar_done
p2_scalar_loop:
    vmovsd xmm1, [r8]       # A[j][i]
    vmulsd xmm1, xmm1, xmm0 # Wait, xmm0 is not y_2[j] scalar. ymm0 is broadcast.
    # We need the scalar value of y_2[j]. We can extract it from ymm0 or reload from memory.
    # Reloading from rcx (which still points to y_2[j]) is safe.
    vmovsd xmm2, [rcx]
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

    add  rsp, 8       # clean up local variable
    vzeroupper
done:
    pop  r10
    pop  r11
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    pop  rbp
    ret
    .size mvt, .-mvt

    .section .note.GNU-stack,"",@progbits
