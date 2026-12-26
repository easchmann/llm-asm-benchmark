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
    subq    $16, %rsp         # local space for alpha and beta

    # Parameters at function entry (System V AMD64 ABI):
    # %rdi  = n
    # %xmm0 = alpha
    # %xmm1 = beta
    # %rsi  = A
    # %rdx  = u1
    # %rcx  = v1
    # %r8   = u2
    # %r9   = v2
    # [%rsp+8]  = w   (before our subq, these were at orig_rsp+8, etc.)
    # [%rsp+16] = x
    # [%rsp+24] = y
    # [%rsp+32] = z
    # After push rbp, 5 more pushes, and subq 16:
    # current rsp = orig_rsp - 8 - 40 - 16 = orig_rsp - 64
    # So:
    # w  is at [rsp + 64 + 8]  = [rsp + 72]
    # x  is at [rsp + 64 + 16] = [rsp + 80]
    # y  is at [rsp + 64 + 24] = [rsp + 88]
    # z  is at [rsp + 64 + 32] = [rsp + 96]

    # Save n, alpha, beta
    movq    %rdi, %r12        # r12 = n
    movsd   %xmm0, -16(%rbp)  # save alpha
    movsd   %xmm1, -8(%rbp)   # save beta

    # Save pointers
    movq    %rsi, %rbx        # rbx = A
    movq    %rdx, %r13        # r13 = u1
    movq    %rcx, %r14        # r14 = v1
    movq    %r8,  %r15        # r15 = u2

    # Load remaining pointers into registers
    movq    72(%rsp), %r10    # r10 = w
    movq    80(%rsp), %r11    # r11 = x
    # y and z will be loaded on demand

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
    movsd   (%r9,  %rsi, 8), %xmm3   # v2[j]

    # temp = u1[i]*v1[j] + u2[i]*v2[j]
    movsd   %xmm0, %xmm4
    mulsd   %xmm2, %xmm4              # u1[i] * v1[j]
    mulsd   %xmm3, %xmm1              # u2[i] * v2[j]  (clobbers xmm1, but we re-load next iter)
    addsd   %xmm4, %xmm1              # sum

    # A[i*n+j] += sum
    addsd   %xmm1, (%rdi, %rsi, 8)

    # Re-load u2[i] for next j
    movsd   (%r15, %rax, 8), %xmm1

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
    movsd   88(%rsp), %r8
    movsd   (%r8, %rsi, 8), %xmm2     # y[j]

    # sum += A[j*n+i] * y[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    addq    $1, %rsi
    jmp     .Lphase2_j

.Lphase2_next_i:
    # x[i] += beta * sum
    mulsd   %xmm5, %xmm0
    addsd   %xmm0, (%r11, %rax, 8)

    addq    $1, %rax
    jmp     .Lphase2_i

.Lphase2_done:
    # =========================================================
    # Phase 3: x[i] += z[i]
    # =========================================================
    movq    96(%rsp), %r8             # z pointer

    movq    $0, %rax
.Lphase3_i:
    cmpq    %r12, %rax
    jge     .Lphase3_done

    movsd   (%r8, %rax, 8), %xmm0
    addsd   %xmm0, (%r11, %rax, 8)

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
    movsd   (%r11, %rsi, 8), %xmm2

    # sum += A[i*n+j] * x[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    addq    $1, %rsi
    jmp     .Lphase4_j

.Lphase4_next_i:
    # w[i] += alpha * sum
    mulsd   %xmm5, %xmm0
    addsd   %xmm0, (%r10, %rax, 8)

    addq    $1, %rax
    jmp     .Lphase4_i

.Lend:
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemver, .-gemver
