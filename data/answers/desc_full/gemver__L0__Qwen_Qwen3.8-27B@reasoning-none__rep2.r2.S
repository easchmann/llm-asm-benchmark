.globl gemver
.type gemver, @function
.text

# System V ABI arguments:
#   %rdi  = n
#   %xmm0 = alpha
#   %xmm1 = beta
#   %rdx  = A
#   %rcx  = u1
#   %r8   = v1
#   %r9   = u2
#   %r10  = v2
#   %r11  = w
#   [rsp+8]  = x  (first 7 args in registers, 8th on stack)
#   [rsp+16] = y
#   [rsp+24] = z

# Callee-saved: %rbx, %r12, %r13, %r14, %r15

gemver:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load x, y, z from stack
    # After push rbp, rsp points to old rsp-8
    # Then push 5 registers, rsp is now rbp - 40
    # Original [rsp] (before any pushes) had x at [rsp+8] (first 7 args in regs)
    # Actually, let's be more careful:
    # On entry: rsp points to stack. x is at [rsp], y at [rsp+8], z at [rsp+16]
    # After push %rbp: rsp -= 8, so x is at [rsp+8], y at [rsp+16], z at [rsp+24]
    # After 5 more pushes: rsp -= 40, so x is at [rsp+48], y at [rsp+56], z at [rsp+64]
    # But using rbp: rbp = entry_rsp + 8 (after push rbp)
    # So entry_rsp = rbp - 8
    # x is at [rbp - 8], y at [rbp], z at [rbp + 8]
    
    movq -8(%rbp), %r12   # x
    movq 0(%rbp), %r13    # y
    movq 8(%rbp), %r14    # z

    # Save alpha, beta
    movsd %xmm0, %xmm2
    movsd %xmm1, %xmm3

    # ============================================================
    # Loop 1: A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ============================================================
    movq $0, %rsi
.L1_outer:
    cmpq %rsi, %rdi
    jge .L1_done

    movsd (%rcx, %rsi, 8), %xmm4   # u1[i]
    movsd (%r9,  %rsi, 8), %xmm5   # u2[i]
    movq $0, %rbx

.L1_inner:
    cmpq %rbx, %rdi
    jge .L1_inner_done

    # idx = i*n + j
    movq %rsi, %r15
    imulq %rdi, %r15
    addq %rbx, %r15
    leaq (%rdx, %r15, 8), %r15

    movsd (%r8,  %rbx, 8), %xmm6
    movsd (%r10, %rbx, 8), %xmm7
    mulsd %xmm4, %xmm6
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6

    movsd (%r15), %xmm8
    addsd %xmm6, %xmm8
    movsd %xmm8, (%r15)

    addq $1, %rbx
    jmp .L1_inner

.L1_inner_done:
    incq %rsi
    jmp .L1_outer
.L1_done:

    # ============================================================
    # Loop 2: x[i] += beta * sum_j A[j*n+i] * y[j]
    # ============================================================
    movq $0, %rsi
.L2_outer:
    cmpq %rsi, %rdi
    jge .L2_done

    xorpd %xmm4, %xmm4
    movq $0, %rbx

.L2_inner:
    cmpq %rbx, %rdi
    jge .L2_inner_done

    # idx = j*n + i
    movq %rbx, %r15
    imulq %rdi, %r15
    addq %rsi, %r15
    leaq (%rdx, %r15, 8), %r15

    movsd (%r15), %xmm5
    mulsd (%r13, %rbx, 8), %xmm5
    addsd %xmm5, %xmm4

    addq $1, %rbx
    jmp .L2_inner

.L2_inner_done:
    mulsd %xmm3, %xmm4
    movsd (%r12, %rsi, 8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r12, %rsi, 8)

    incq %rsi
    jmp .L2_outer
.L2_done:

    # ============================================================
    # Loop 3: x[i] += z[i]
    # ============================================================
    movq $0, %rsi
.L3_loop:
    cmpq %rsi, %rdi
    jge .L3_done

    movsd (%r14, %rsi, 8), %xmm4
    addsd (%r12, %rsi, 8), %xmm4
    movsd %xmm4, (%r12, %rsi, 8)

    incq %rsi
    jmp .L3_loop
.L3_done:

    # ============================================================
    # Loop 4: w[i] += alpha * sum_j A[i*n+j] * x[j]
    # ============================================================
    movq $0, %rsi
.L4_outer:
    cmpq %rsi, %rdi
    jge .L4_done

    xorpd %xmm4, %xmm4
    movq $0, %rbx

.L4_inner:
    cmpq %rbx, %rdi
    jge .L4_inner_done

    # idx = i*n + j
    movq %rsi, %r15
    imulq %rdi, %r15
    addq %rbx, %r15
    leaq (%rdx, %r15, 8), %r15

    movsd (%r15), %xmm5
    mulsd (%r12, %rbx, 8), %xmm5
    addsd %xmm5, %xmm4

    addq $1, %rbx
    jmp .L4_inner

.L4_inner_done:
    mulsd %xmm2, %xmm4
    movsd (%r11, %rsi, 8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r11, %rsi, 8)

    incq %rsi
    jmp .L4_outer
.L4_done:

    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq

.size gemver, .-gemver
