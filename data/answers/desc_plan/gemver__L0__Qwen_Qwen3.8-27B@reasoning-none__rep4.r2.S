	.text
	.globl gemver
	.type gemver, @function
	.code 64

# gemver(n, alpha, beta, A, u1, v1, u2, v2, w, x, y, z)
# Arguments:
#   rdi  = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi  = A
#   rdx  = u1
#   rcx  = v1
#   r8   = u2
#   r9   = v2
#   [rsp+8]  = w
#   [rsp+16] = x
#   [rsp+24] = y
#   [rsp+32] = z

gemver:
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %rbp

    # Save stack arguments
    # After 6 pushes, RSP = entry_RSP - 48
    # entry_RSP: [0]=ret, [8]=w, [16]=x, [24]=y, [32]=z
    # Current RSP points to saved %rbp, so:
    #   [rsp+0]  = saved rbp
    #   [rsp+8]  = saved rbx
    #   [rsp+16] = saved r12
    #   [rsp+24] = saved r13
    #   [rsp+32] = saved r14
    #   [rsp+40] = saved r15
    #   [rsp+48] = return address
    #   [rsp+56] = w
    #   [rsp+64] = x
    #   [rsp+72] = y
    #   [rsp+80] = z
    movq    56(%rsp), %r12     # r12 = w
    movq    64(%rsp), %r13     # r13 = x
    movq    72(%rsp), %r14     # r14 = y
    movq    80(%rsp), %rbx     # rbx = z

    # Save register arguments to callee-saved / dedicated registers
    movq    %rdi, %rcx         # rcx = n
    movq    %rsi, %r15         # r15 = A
    movq    %rdx, %r8          # r8 = u1
    movq    %rcx, %r11         # This is wrong again. Let me be super careful.

    # OK here is the clean plan:
    # I will NOT overwrite rcx until I've saved v1.
    # On entry: rdi=n, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
    # I want:
    #   rcx = n
    #   r15 = A
    #   r8  = u1
    #   r9  = v2
    #   r10 = u2
    #   r11 = v1
    # So:
    movq    %r8, %r10          # r10 = u2
    movq    %rcx, %r11         # r11 = v1
    movq    %rdx, %r8          # r8 = u1
    movq    %rsi, %r15         # r15 = A
    movq    %rdi, %rcx         # rcx = n
    # r9 is already v2

    # Allocate stack for XMM saves
    subq    $128, %rsp
    andq    $-16, %rsp

    # Save XMM0-7
    movapd  %xmm0, 0(%rsp)
    movapd  %xmm1, 16(%rsp)
    movapd  %xmm2, 32(%rsp)
    movapd  %xmm3, 48(%rsp)
    movapd  %xmm4, 64(%rsp)
    movapd  %xmm5, 80(%rsp)
    movapd  %xmm6, 96(%rsp)
    movapd  %xmm7, 112(%rsp)

    # Check n == 0
    testq   %rcx, %rcx
    jz      .Ldone

    # =====================================================
    # Phase 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    # r15=A, r8=u1, r11=v1, r10=u2, r9=v2, rcx=n
    # =====================================================
    movq    $0, %rdx             # i = 0
.Lp1_i:
    cmpq    %rcx, %rdx
    jge     .Lp1_done
    movsd   (%r8, %rdx, 8), %xmm4    # u1[i]
    movsd   (%r10, %rdx, 8), %xmm5   # u2[i]
    movq    %rdx, %rax
    imulq   %rcx, %rax               # rax = i * n
    leaq    (%r15, %rax, 8), %rsi    # rsi = &A[i*n]
    movq    $0, %rax             # j = 0
.Lp1_j:
    cmpq    %rcx, %rax
    jge     .Lp1_next_i
    leaq    (%rax, %rax, 4), %rdx     # rdx = 6*j
    leaq    (%rdx, %rax, 2), %rdx     # rdx = 8*j
    movsd   (%r11, %rdx), %xmm0       # v1[j]
    mulsd   %xmm4, %xmm0
    movsd   (%r9, %rdx), %xmm1         # v2[j]
    mulsd   %xmm5, %xmm1
    addsd   %xmm1, %xmm0
    movsd   (%rsi, %rdx), %xmm2        # A[i*n+j]
    addsd   %xmm0, %xmm2
    movsd   %xmm2, (%rsi, %rdx)
    incq    %rax
    jmp     .Lp1_j
.Lp1_next_i:
    incq    %rdx
    jmp     .Lp1_i
.Lp1_done:

    # =====================================================
    # Phase 2: x[i] += beta * sum_j A[j*n+i]*y[j]
    # r15=A, r14=y, r13=x, rcx=n, xmm1=beta (reload from stack)
    # =====================================================
    movsd   16(%rsp), %xmm3        # xmm3 = beta
    movq    $0, %rdx             # i = 0
.Lp2_i:
    cmpq    %rcx, %rdx
    jge     .Lp2_done
    xorpd   %xmm0, %xmm0           # sum = 0
    movq    $0, %rax             # j = 0
.Lp2_j:
    cmpq    %rcx, %rax
    jge     .Lp2_acc
    movq    %rax, %r8
    imulq   %rcx, %r8             # r8 = j*n
    addq    %rdx, %r8             # r8 = j*n + i
    imulq   $8, %r8               # r8 = (j*n+i)*8
    movsd   (%r15, %r8), %xmm1    # A[j*n+i]
    movsd   (%r14, %rax, 8), %xmm2 # y[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .Lp2_j
.Lp2_acc:
    mulsd   %xmm3, %xmm0           # xmm0 = beta * sum
    leaq    (%r13, %rdx, 8), %rax  # rax = &x[i]
    movsd   (%rax), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rax)
    incq    %rdx
    jmp     .Lp2_i
.Lp2_done:

    # =====================================================
    # Phase 3: x[i] += z[i]
    # r13=x, rbx=z, rcx=n
    # =====================================================
    movq    $0, %rdx
.Lp3_i:
    cmpq    %rcx, %rdx
    jge     .Lp3_done
    leaq    (%r13, %rdx, 8), %rax
    leaq    (%rbx, %rdx, 8), %rdx2
    # Can't use rdx2. Let me use rsi.
    leaq    (%rbx, %rdx, 8), %rsi
    movsd   (%rsi), %xmm0          # z[i]
    movsd   (%rax), %xmm1          # x[i]
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rax)
    incq    %rdx
    jmp     .Lp3_i
.Lp3_done:

    # =====================================================
    # Phase 4: w[i] += alpha * sum_j A[i*n+j]*x[j]
    # r15=A, r13=x, r12=w, rcx=n, xmm0=alpha (reload from stack)
    # =====================================================
    movsd   0(%rsp), %xmm3         # xmm3 = alpha
    movq    $0, %rdx             # i = 0
.Lp4_i:
    cmpq    %rcx, %rdx
    jge     .Lp4_done
    movq    %rdx, %rax
    imulq   %rcx, %rax               # rax = i*n
    leaq    (%r15, %rax, 8), %rsi    # rsi = &A[i*n]
    xorpd   %xmm0, %xmm0           # sum = 0
    movq    $0, %rax             # j = 0
.Lp4_j:
    cmpq    %rcx, %rax
    jge     .Lp4_acc
    leaq    (%rax, %rax, 4), %rdx     # rdx = 6*j
    leaq    (%rdx, %rax, 2), %rdx     # rdx = 8*j
    movsd   (%rsi, %rdx), %xmm1       # A[i*n+j]
    movsd   (%r13, %rdx), %xmm2       # x[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .Lp4_j
.Lp4_acc:
    mulsd   %xmm3, %xmm0           # xmm0 = alpha * sum
    leaq    (%r12, %rdx, 8), %rax  # rax = &w[i]
    movsd   (%rax), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rax)
    incq    %rdx
    jmp     .Lp4_i
.Lp4_done:

.Ldone:
    movapd  0(%rsp), %xmm0
    movapd  16(%rsp), %xmm1
    movapd  32(%rsp), %xmm2
    movapd  48(%rsp), %xmm3
    movapd  64(%rsp), %xmm4
    movapd  80(%rsp), %xmm5
    movapd  96(%rsp), %xmm6
    movapd  112(%rsp), %xmm7
    addq    $128, %rsp
    andq    $-16, %rsp
    popq    %rbp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    ret

	.size gemver, .-gemver
