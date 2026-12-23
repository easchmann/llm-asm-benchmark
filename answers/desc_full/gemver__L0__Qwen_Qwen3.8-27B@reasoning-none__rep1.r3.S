.text
.globl gemver
.type gemver, @function

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    subq    $32, %rsp         # 16 bytes for alpha and beta

    # Parameters at function entry (System V AMD64 ABI):
    # %rdi  = n
    # %xmm0 = alpha
    # %xmm1 = beta
    # %rsi  = A
    # %rdx  = u1
    # %rcx  = v1
    # %r8   = u2
    # %r9   = v2
    # [orig_rsp+8]  = w
    # [orig_rsp+16] = x
    # [orig_rsp+24] = y
    # [orig_rsp+32] = z
    # After push rbp (8), 7 more pushes (56), subq 32:
    # current rsp = orig_rsp - 8 - 56 - 32 = orig_rsp - 96
    # w  is at [rsp + 96 + 8]  = [rsp + 104]
    # x  is at [rsp + 96 + 16] = [rsp + 112]
    # y  is at [rsp + 96 + 24] = [rsp + 120]
    # z  is at [rsp + 96 + 32] = [rsp + 128]

    # Save n, alpha, beta
    movq    %rdi, %r12        # r12 = n
    movsd   %xmm0, -16(%rbp)  # save alpha
    movsd   %xmm1, -8(%rbp)   # save beta

    # Save pointers
    movq    %rsi, %rbx        # rbx = A
    movq    %rdx, %r13        # r13 = u1
    movq    %rcx, %r14        # r14 = v1
    movq    %r8,  %r15        # r15 = u2
    movq    %r9,  %r10        # r10 = v2

    # Load remaining pointers into registers
    movq    104(%rsp), %r11   # r11 = w
    movq    112(%rsp), %r13   # r13 = x (reuse, but r13 was u1; let's use different)
    # Wait, let me redo register allocation more carefully
    # r13 = u1, r14 = v1, r15 = u2, r10 = v2, rbx = A
    # Need: w, x, y, z
    # r11 = w
    # r13 = x (overwriting u1 is fine after phase 1)
    # Let me use r8 for y, r9 for z

    movq    120(%rsp), %r8    # r8 = y
    movq    128(%rsp), %r9    # r9 = z
    movq    112(%rsp), %r13   # r13 = x (u1 no longer needed after phase 1)

    # Check if n <= 0
    cmpq    $0, %r12
    jle     .Lend

    # =========================================================
    # Phase 1: A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
    # =========================================================
    movq    $0, %rax              # i = 0
.Lphase1_i:
    cmpq    %r12, %rax
    jge     .Lphase1_done

    # Load u1[i] and u2[i]
    movsd   (%r14, %rax, 8), %xmm0   # u1[i]  (r14 was v1, oops)
    # Let me fix: r13=u1, r14=v1, r15=u2, r10=v2
    movsd   (%r13, %rax, 8), %xmm0   # u1[i]
    movsd   (%r15, %rax, 8), %xmm1   # u2[i]

    # Compute row start: A + i*n*8
    movq    %r12, %rcx
    imulq   %rax, %rcx
    leaq    (%rbx, %rcx, 8), %rdi    # &A[i*n]

    movq    $0, %rsi                  # j = 0
.Lphase1_j:
    cmpq    %r12, %rsi
    jge     .Lphase1_next_i

    # v1[j] and v2[j]
    movsd   (%r14, %rsi, 8), %xmm2   # v1[j]
    movsd   (%r10, %rsi, 8), %xmm3   # v2[j]

    # temp = u1[i]*v1[j]
    movsd   %xmm0, %xmm4
    mulsd   %xmm2, %xmm4              # u1[i] * v1[j]

    # temp2 = u2[i]*v2[j]
    movsd   %xmm1, %xmm5
    mulsd   %xmm3, %xmm5              # u2[i] * v2[j]

    # sum = temp + temp2
    addsd   %xmm5, %xmm4              # xmm4 = u1[i]*v1[j] + u2[i]*v2[j]

    # A[i*n+j] += sum
    addsd   %xmm4, (%rdi, %rsi, 8)

    addq    $1, %rsi
    jmp     .Lphase1_j

.Lphase1_next_i:
    addq    $1, %rax
    jmp     .Lphase1_i

.Lphase1_done:
    # =========================================================
    # Phase 2: x[i] += beta * sum_j(A[j*n+i] * y[j])
    # =========================================================
    movsd   -8(%rbp), %xmm5           # beta

    movq    $0, %rax                  # i = 0
.Lphase2_i:
    cmpq    %r12, %rax
    jge     .Lphase2_done

    xorpd   %xmm0, %xmm0              # sum = 0.0

    movq    $0, %rsi                  # j = 0
.Lphase2_j:
    cmpq    %r12, %rsi
    jge     .Lphase2_next_i

    # A[j*n + i]
    movq    %r12, %rcx
    imulq   %rsi, %rcx
    leaq    (%rbx, %rcx, 8), %rdi
    movsd   (%rdi, %rax, 8), %xmm1   # A[j*n+i]

    # y[j]
    movsd   (%r8, %rsi, 8), %xmm2     # y[j]

    # sum += A[j*n+i] * y[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    addq    $1, %rsi
    jmp     .Lphase2_j

.Lphase2_next_i:
    # x[i] += beta * sum
    mulsd   %xmm5, %xmm0
    addsd   %xmm0, (%r13, %rax, 8)

    addq    $1, %rax
    jmp     .Lphase2_i

.Lphase2_done:
    # =========================================================
    # Phase 3: x[i] += z[i]
    # =========================================================
    movq    $0, %rax
.Lphase3_i:
    cmpq    %r12, %rax
    jge     .Lphase3_done

    movsd   (%r9, %rax, 8), %xmm0
    addsd   %xmm0, (%r13, %rax, 8)

    addq    $1, %rax
    jmp     .Lphase3_i

.Lphase3_done:
    # =========================================================
    # Phase 4: w[i] += alpha * sum_j(A[i*n+j] * x[j])
    # =========================================================
    movsd   -16(%rbp), %xmm5          # alpha

    movq    $0, %rax                  # i = 0
.Lphase4_i:
    cmpq    %r12, %rax
    jge     .Lend

    xorpd   %xmm0, %xmm0              # sum = 0.0

    # Row start: A + i*n*8
    movq    %r12, %rcx
    imulq   %rax, %rcx
    leaq    (%rbx, %rcx, 8), %rdi     # &A[i*n]

    movq    $0, %rsi                  # j = 0
.Lphase4_j:
    cmpq    %r12, %rsi
    jge     .Lphase4_next_i

    # A[i*n + j]
    movsd   (%rdi, %rsi, 8), %xmm1

    # x[j]
    movsd   (%r13, %rsi, 8), %xmm2

    # sum += A[i*n+j] * x[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    addq    $1, %rsi
    jmp     .Lphase4_j

.Lphase4_next_i:
    # w[i] += alpha * sum
    mulsd   %xmm5, %xmm0
    addsd   %xmm0, (%r11, %rax, 8)

    addq    $1, %rax
    jmp     .Lphase4_i

.Lend:
    addq    $32, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemver, .-gemver
