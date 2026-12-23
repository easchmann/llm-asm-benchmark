    .globl gemver
    .text
    .type gemver, @function

gemver:
    # Arguments (System V AMD64 ABI):
    # %rdi = n
    # %rsi = alpha (lower 64 bits)
    # %rdx = beta  (lower 64 bits)
    # %rcx = A
    # %r8  = u1
    # %r9  = v1
    # stack: u2, v2, w, x, y, z

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    subq    $8, %rsp              # align stack to 16 bytes (was 16-aligned on entry, now: 16-8=8 after rbp push, then 6 pushes of 8 = 48, total 56, minus 8 = 48... let me recalculate)
                                  # Actually: entry RSP is 16-aligned. push rbp: RSP-8 (not aligned). push r15..rbx (5 pushes): RSP-48 more, total RSP-56. subq $8: RSP-64. 64 is 16-aligned. Good.

    # Load arguments
    movq    %rdi, %r15            # n
    movsd   %rsi, %xmm10          # alpha (movsd can read from general-purpose register? No! movsd is for memory/XMM. We need to move the double from %rsi to an XMM register.)
                                  # %rsi contains the double as bits. We can use:
                                  #   movq %rsi, %r11; movsd ... no, movsd source must be mem or xmm.
                                  # Actually, we can do:
                                  #   movaps/movd? No. The correct way:
                                  #   The double is in %rsi. We need to get it into an XMM register.
                                  #   We can use:
                                  #     movq %rsi, %rax
                                  #     movsd ... no, still memory source.
                                  #   
                                  #   Actually, movsd can take a 64-bit general register as source in newer ABIs? Let me check.
                                  #   No, movsd src is mem or xmm. 
                                  #   
                                  #   Workaround: store to memory or use movq into xmm (which works for 64-bit values).
                                  #   movq %rsi, %xmm10  - this works! movq can move 64 bits from GPR to XMM.
                                  
    # Let me redo this properly.
    movq    %rdi, %r15            # n
    movq    %rsi, %xmm10          # alpha (64-bit move from GPR to XMM)
    movq    %rdx, %xmm11          # beta  (64-bit move from GPR to XMM)
    movq    %rcx, %r12            # A
    movq    %r8,  %r13            # u1
    movq    %r9,  %r14            # v1
    
    movq    8(%rbp), %rbx         # u2
    movq    16(%rbp), %r11        # v2  (r11 is caller-saved but we've already saved what we need)
                                  # Wait, r11 is caller-saved. We should use a callee-saved reg. But we've used r12-r15, rbx. 
                                  # Let's use: rbx=u2, and we need v2, w, x, y, z. That's 5 more.
                                  # Available callee-saved: r12(A), r13(u1), r14(v1), r15(n), rbx(u2).
                                  # We need v2, w, x, y, z = 5 more. We have rbp (stack base). 
                                  # Let me use rbp-relative for these, or use more pushes.
                                  # Actually, I only saved rbx, r12-r15. Let me save more registers.
                                  # Let me restructure the prologue.

    # This approach is getting messy. Let me just use stack for the less-used pointers and reload as needed.
    # For simplicity, I'll reload w, x, y, z from the stack when needed.

    # Register plan:
    # r15 = n
    # xmm10 = alpha
    # xmm11 = beta
    # r12 = A
    # r13 = u1
    # r14 = v1
    # rbx = u2
    # r11 = v2 (caller-saved, but we control usage within function)
    # For w, x, y, z: reload from stack when needed.

    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    testq   %r15, %r15
    jle     .Lphase2

    movq    $0, %r11              # i = 0  (using r11 temporarily for i; v2 will be reloaded)

.Lphase1_i:
    cmpq    %r15, %r11
    jge     .Lphase2

    # Load u1[i] and u2[i]
    leaq    (%r13, %r11, 8), %rsi   # &u1[i]
    leaq    (%rbx, %r11, 8), %rdi   # &u2[i]
    movsd   (%rsi), %xmm12          # u1[i]
    movsd   (%rdi), %xmm13          # u2[i]

    # Compute row pointer: A + i*n
    movq    %r11, %rax
    imulq   %r15, %rax              # rax = i * n
    leaq    (%r12, %rax, 8), %rax   # rax = &A[i*n]

    # Load v2 pointer (we need v2[j], so we need the base of v2)
    movq    16(%rbp), %rdi          # v2 base

    # j loop
    movq    $0, %rsi                # j = 0

.Lphase1_j:
    cmpq    %r15, %rsi
    jge     .Lphase1_i_done

    # term = u1[i]*v1[j] + u2[i]*v2[j]
    leaq    (%r14, %rsi, 8), %rdx   # &v1[j]
    leaq    (%rdi, %rsi, 8), %rcx   # &v2[j]
    movsd   (%rdx), %xmm14          # v1[j]
    movsd   (%rcx), %xmm15          # v2[j]
    mulsd   %xmm12, %xmm14          # u1[i] * v1[j]
    mulsd   %xmm13, %xmm15          # u2[i] * v2[j]
    addsd   %xmm15, %xmm14          # sum

    # A[i*n + j] += term
    leaq    (%rax, %rsi, 8), %rcx   # &A[i*n+j]
    movsd   (%rcx), %xmm15
    addsd   %xmm14, %xmm15
    movsd   %xmm15, (%rcx)

    addq    $1, %rsi
    jmp     .Lphase1_j

.Lphase1_i_done:
    addq    $1, %r11
    jmp     .Lphase1_i

.Lphase2:
    # Phase 2: x[i] += beta * sum_j A[j*n+i] * y[j]
    movq    $0, %r11                # i = 0

.Lphase2_i:
    cmpq    %r15, %r11
    jge     .Lphase3

    # temp = 0.0
    xorpd   %xmm12, %xmm12

    # Load y pointer
    movq    40(%rbp), %rdi          # y base

    # j loop
    movq    $0, %rsi                # j = 0

.Lphase2_j:
    cmpq    %r15, %rsi
    jge     .Lphase2_i_done

    # A[j*n + i]
    movq    %rsi, %rax
    imulq   %r15, %rax              # rax = j * n
    leaq    (%rax, %r11), %rax      # rax = j*n + i
    leaq    (%r12, %rax, 8), %rax   # &A[j*n+i]

    leaq    (%rdi, %rsi, 8), %rcx   # &y[j]

    movsd   (%rax), %xmm13
    movsd   (%rcx), %xmm14
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm12

    addq    $1, %rsi
    jmp     .Lphase2_j

.Lphase2_i_done:
    # x[i] += beta * temp
    mulsd   %xmm11, %xmm12          # beta * temp
    movq    32(%rbp), %rdi          # x base
    leaq    (%rdi, %r11, 8), %rcx   # &x[i]
    movsd   (%rcx), %xmm13
    addsd   %xmm12, %xmm13
    movsd   %xmm13, (%rcx)

    addq    $1, %r11
    jmp     .Lphase2_i

.Lphase3:
    # Phase 3: x[i] += z[i]
    movq    $0, %r11                # i = 0

.Lphase3_i:
    cmpq    %r15, %r11
    jge     .Lphase4

    movq    32(%rbp), %rdi          # x base
    movq    48(%rbp), %rdx          # z base
    leaq    (%rdi, %r11, 8), %rcx   # &x[i]
    leaq    (%rdx, %r11, 8), %rax   # &z[i]
    movsd   (%rax), %xmm12
    movsd   (%rcx), %xmm13
    addsd   %xmm12, %xmm13
    movsd   %xmm13, (%rcx)

    addq    $1, %r11
    jmp     .Lphase3_i

.Lphase4:
    # Phase 4: w[i] += alpha * sum_j A[i*n+j] * x[j]
    movq    $0, %r11                # i = 0

.Lphase4_i:
    cmpq    %r15, %r11
    jge     .Ldone

    xorpd   %xmm12, %xmm12

    movq    $0, %rsi                # j = 0

.Lphase4_j:
    cmpq    %r15, %rsi
    jge     .Lphase4_i_done

    # A[i*n + j]
    movq    %r11, %rax
    imulq   %r15, %rax              # rax = i * n
    leaq    (%rax, %rsi), %rax      # rax = i*n + j
    leaq    (%r12, %rax, 8), %rax   # &A[i*n+j]

    movq    32(%rbp), %rdi          # x base
    leaq    (%rdi, %rsi, 8), %rcx   # &x[j]

    movsd   (%rax), %xmm13
    movsd   (%rcx), %xmm14
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm12

    addq    $1, %rsi
    jmp     .Lphase4_j

.Lphase4_i_done:
    mulsd   %xmm10, %xmm12          # alpha * temp
    movq    24(%rbp), %rdi          # w base
    leaq    (%rdi, %r11, 8), %rcx   # &w[i]
    movsd   (%rcx), %xmm13
    addsd   %xmm12, %xmm13
    movsd   %xmm13, (%rcx)

    addq    $1, %r11
    jmp     .Lphase4_i

.Ldone:
    addq    $8, %rsp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size gemver, .-gemver
