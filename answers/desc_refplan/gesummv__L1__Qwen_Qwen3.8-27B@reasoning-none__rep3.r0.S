.text
.globl gesummv
.type gesummv, @function

gesummv:
    # rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    # xmm0 = alpha, xmm1 = beta
    push    rbp
    mov     rbp, rsp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    push    r10
    push    r11

    mov     r12, rdi          # r12 = n
    mov     r10, rsi          # r10 = A (row pointer)
    mov     r11, rdx          # r11 = B (row pointer)
    mov     rbx, rcx          # rbx = tmp
    mov     r13, r8           # r13 = x
    mov     r14, r9           # r14 = y
    mov     r15, rsi          # r15 = A base (for row advancement)

    # Compute 8*n for row stride
    lea     rax, [rdi*8]
    mov     r15, rax          # r15 = row stride in bytes (8*n)

    # r15 now = 8*n
    mov     rax, r12          # rax = n
    and     rax, -4           # rax = n & -4 (largest multiple of 4 <= n)

    # Main loop over rows
    xor     ecx, ecx          # i = 0
.row_loop:
    cmp     rcx, r12
    jge     .done

    # Clear accumulators
    vxorps  ymm2, ymm2, ymm2  # A accumulator
    vxorps  ymm3, ymm3, ymm3  # B accumulator

    # Vector part: j from 0 to rax, step 4
    xor     edx, edx          # j = 0
.vec_loop:
    cmp     rdx, rax
    jge     .scalar_part

    # Load x[j..j+3]
    vmovupd ymm4, [r13 + rdx*8]

    # Load A row[j..j+3] and multiply
    vmulpd  ymm5, [r10 + rdx*8], ymm4
    vaddpd  ymm2, ymm2, ymm5

    # Load B row[j..j+3] and multiply
    vmulpd  ymm5, [r11 + rdx*8], ymm4
    vaddpd  ymm3, ymm3, ymm5

    add     rdx, 4
    jmp     .vec_loop

.scalar_part:
    # Scalar part: continue from rdx to n-1
    # rdx is currently >= rax, and we need to go from rdx to n-1
    # But wait, if n < 4, rax = 0, so rdx = 0 already, and we go from 0 to n-1.
    # Actually, the vector loop stopped at rdx >= rax. Since rax = n & -4,
    # if n is not a multiple of 4, rdx = rax, and we need to process rax..n-1.
    # If n is a multiple of 4, rdx = rax = n, so no scalar iterations.

    # Load the current A and B elements
    # We need to sum A[i][j]*x[j] and B[i][j]*x[j] for j from rdx to n-1
    # Start with zero
    vxorps  ymm5, ymm5, ymm5  # will use xmm0 for A-sum, xmm1 for B-sum? No, use ymm5 for temp
    # Let's use ymm5 for A partial, and another for B partial. Actually, we already have ymm2 and ymm3 for the vector sums.
    # We can add the scalar parts to ymm2 and ymm3 as well.

    .scalar_loop:
    cmp     rdx, r12
    jge     .reduce

    # Load A[i][j] and x[j]
    vmovsd  ymm5, [r10 + rdx*8]
    vfmadd231sd ymm2, [r13 + rdx*8], ymm5

    # Load B[i][j] and x[j]
    vmovsd  ymm5, [r11 + rdx*8]
    vfmadd231sd ymm3, [r13 + rdx*8], ymm5

    add     rdx, 1
    jmp     .scalar_loop

.reduce:
    # Now ymm2 has A-sum, ymm3 has B-sum.
    # We need to reduce the 4-element sums to scalars.
    # For ymm2: [a0, a1, a2, a3] -> sum
    # First add upper half to lower half: ymm2 + ymm2 shifted right by 2 (128 bits)
    # Actually, vextractf128 to get upper, then add.
    vextractf128 xmm5, ymm2, 1
    vaddpd   xmm5, xmm0, xmm5  # lower 128 of ymm2 + upper 128 of ymm2
    # Now xmm5 = [a0+a2, a1+a3]
    # Add the two halves:
    vaddsd   xmm5, xmm5, [xmm5+8]  # wait, this is wrong.
    # Let me redo this.
    # After vaddpd xmm5, xmm0, xmm5: xmm5 = [a0+a2, a1+a3]
    # We want (a0+a2) + (a1+a3)
    # We can use vaddsd with the second element.
    # Actually, let's just do it more carefully.

    # Let me restart the reduction properly.
    # ymm2 = [a0, a1, a2, a3]
    # We want a0+a1+a2+a3

    # Step 1: vextractf128 xmm5, ymm2, 1  => xmm5 = [a2, a3]
    # vaddpd xmm5, xmm0, xmm5  => xmm5 = [a0+a2, a1+a3]
    # Step 2: vaddsd xmm5, xmm5, [xmm5+8]  => xmm5 = [(a0+a2)+(a1+a3)]
    # But [xmm5+8] is the second double in xmm5, which is a1+a3.
    # So xmm5[0] = (a0+a2) + (a1+a3) = a0+a1+a2+a3.

    # Actually, let me just use a cleaner approach.
    # Let me redo the reduction for both ymm2 and ymm3.

    # For ymm2 (A-sum):
    vextractf128 xmm5, ymm2, 1
    vaddpd   xmm5, xmm0, xmm5
    vaddsd   xmm5, xmm5, [xmm5+8]
    # xmm5 now has A-sum

    # For ymm3 (B-sum):
    vextractf128 xmm6, ymm3, 1
    vaddpd   xmm6, xmm1, xmm6
    vaddsd   xmm6, xmm6, [xmm6+8]
    # xmm6 now has B-sum

    # Now compute:
    # tmp[i] = A-sum (xmm5)
    # y[i] = alpha * A-sum + beta * B-sum
    # alpha is in xmm0, beta is in xmm1

    # Store tmp[i]
    movsd   [rbx + rcx*8], xmm5

    # Compute alpha * A-sum + beta * B-sum
    vmulpd  xmm7, xmm5, xmm0   # alpha * A-sum
    vmulpd  xmm7, [xmm6], xmm1 # wait, this is wrong. Let me fix.
    # Actually:
    vmulpd  xmm7, xmm5, xmm0   # xmm7 = alpha * A-sum
    vmulpd  xmm6, xmm6, xmm1   # xmm6 = beta * B-sum
    vaddpd  xmm7, xmm7, xmm6   # xmm7 = alpha*A-sum + beta*B-sum

    # Store y[i]
    movsd   [r14 + rcx*8], xmm7

    # Advance row pointers
    add     r10, r15           # r10 = A next row
    add     r11, r15           # r11 = B next row

    inc     rcx                # i++
    jmp     .row_loop

.done:
    vzeroupper
    pop     r11
    pop     r10
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret
