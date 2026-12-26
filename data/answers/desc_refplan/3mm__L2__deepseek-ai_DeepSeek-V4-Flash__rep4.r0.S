    .text
    .globl mm3
    .type mm3, @function

mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp            # alignment (optional, for 16-byte alignment)

    # Load the extra arguments from stack (after pushes, they are at rsp+56 etc.)
    movq    56(%rsp), %rax      # A
    movq    %rax, A_ptr(%rip)
    movq    64(%rsp), %rax      # B
    movq    %rax, B_ptr(%rip)
    movq    72(%rsp), %rax      # F
    movq    %rax, F_ptr(%rip)
    movq    80(%rsp), %rax      # C
    movq    %rax, C_ptr(%rip)
    movq    88(%rsp), %rax      # D
    movq    %rax, D_ptr(%rip)
    movq    96(%rsp), %rax      # G
    movq    %rax, G_ptr(%rip)

    # Save sizes in callee-saved registers
    movq    %rdi, %r12          # ni
    movq    %rsi, %r13          # nj
    movq    %rdx, %r14          # nk
    movq    %rcx, %r15          # nl
    movq    %r8,  %rbp          # nm
    movq    %r9,  %rbx          # E

    # ------------------------------------------------------------
    # 1. E = A * B   (ni x nj)  = (ni x nk) * (nk x nj)
    # ------------------------------------------------------------
    movq    %r12, %rdi          # p = ni
    movq    %r13, %rsi          # q = nj
    movq    %r14, %rdx          # r = nk
    movq    A_ptr(%rip), %rcx   # Y = A
    movq    B_ptr(%rip), %r8    # Z = B
    movq    %rbx, %r9           # X = E
    call    matmul

    # ------------------------------------------------------------
    # 2. F = C * D   (nj x nl)  = (nj x nm) * (nm x nl)
    # ------------------------------------------------------------
    movq    %r13, %rdi          # p = nj
    movq    %r15, %rsi          # q = nl
    movq    %rbp, %rdx          # r = nm
    movq    C_ptr(%rip), %rcx   # Y = C
    movq    D_ptr(%rip), %r8    # Z = D
    movq    F_ptr(%rip), %r9    # X = F
    call    matmul

    # ------------------------------------------------------------
    # 3. G = E * F   (ni x nl)  = (ni x nj) * (nj x nl)
    # ------------------------------------------------------------
    movq    %r12, %rdi          # p = ni
    movq    %r15, %rsi          # q = nl
    movq    %r13, %rdx          # r = nj
    movq    %rbx, %rcx          # Y = E
    movq    F_ptr(%rip), %r8    # Z = F
    movq    G_ptr(%rip), %r9    # X = G
    call    matmul

    # ------------------------------------------------------------
    # Cleanup
    # ------------------------------------------------------------
    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size mm3, .-mm3

# ------------------------------------------------------------
# matmul:  X = Y * Z   (p x r) * (r x q)
# inputs:
#   rdi = p
#   rsi = q
#   rdx = r
#   rcx = Y (pointer)
#   r8  = Z (pointer)
#   r9  = X (pointer)
# clobbers: rax, rbx, rbp, r10, r11, r12, r13, r14, r15, ymm0-ymm3
# ------------------------------------------------------------
matmul:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rsi               # keep q on stack for row length
    pushq   %rdx               # keep r on stack
    pushq   %rcx               # keep Y start
    pushq   %r8                # keep Z start
    pushq   %r9                # keep X start

    # r12 = q & ~3
    movq    %rsi, %r12
    andq    $-4, %r12

    # r13 = rsi * 8  (row stride for X)
    movq    %rsi, %r13
    shlq    $3, %r13

    # r14 = rdx * 8  (row stride for Y)
    movq    %rdx, %r14
    shlq    $3, %r14

    # r15 = rsi * 8  (row stride for Z)  -- same as X row stride
    movq    %rsi, %r15
    shlq    $3, %r15

    # Loop over rows of X (i from 0 to p-1)
    xorl    %ebp, %ebp          # i = 0
.row_loop:
    cmpq    %rdi, %rbp
    jge     .done

    # Compute row pointer: X + i*rsi*8
    movq    (%rsp), %r8         # get X start from stack
    movq    %rbp, %rax
    imulq   %r13, %rax
    addq    %r8, %rax
    pushq   %rax                # temp: current row of X
    pushq   %rbp                # save i

    # Zero this row
    xorl    %ecx, %ecx
.zero_loop:
    cmpq    %rsi, %rcx
    jge     .zero_done
    movq    (%rsp), %r8         # row ptr
    movq    %rcx, %rax
    shlq    $3, %rax
    movq    $0, (%r8,%rax)
    incq    %rcx
    jmp     .zero_loop
.zero_done:

    # Restore i and row ptr
    popq    %rbp
    popq    %r12                # now r12 = current X row pointer
    # r13 still holds X row stride, r14 holds Y row stride, r15 holds Z stride

    # Loop over k (0 .. r-1)
    xorl    %r11d, %r11d        # k = 0
.k_loop:
    cmpq    (%rsp+8), %r11d     # compare k with r (stored at original rdx)
    jge     .k_done

    # Get Y[i][k]
    # Address = Y_start + i*r14 + k*8
    movq    16(%rsp), %rcx      # Y start
    movq    %rbp, %rax
    imulq   %r14, %rax
    addq    %rcx, %rax
    movq    %r11d, %rdx
    shlq    $3, %rdx
    addq    %rdx, %rax          # address of Y[i][k]
    vbroadcastsd (%rax), %ymm0  # broadcast value

    # Loop over j (vector part, step 4)
    xorl    %eax, %eax
.vector_loop:
    cmpq    %r12, %rax          # compare j with q&~3
    jge     .scalar_tail

    # Address of Z[k][j] = Z_start + k*r15 + j*8
    movq    24(%rsp), %rcx      # Z start
    movq    %r11d, %rdx
    imulq   %r15, %rdx
    addq    %rcx, %rdx
    leaq    (%rdx,%rax,8), %rcx
    vmovupd (%rcx), %ymm2       # Z[k][j..j+3]

    # X[i][j..j+3] += Y[i][k] * Z[k][j..j+3]
    movq    %r12, %rdx
    addq    %rax, %rdx
    leaq    (%rdx, %r12,0), %rdx   # dummy, but correct address is %r12 + rax*8
    # Actually row pointer is r12, use r12 directly:
    movq    %r12, %rcx
    leaq    (%rcx,%rax,8), %rcx
    vmovupd (%rcx), %ymm1
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx)

    addq    $4, %rax
    jmp     .vector_loop

.scalar_tail:
    # scalar for j = q&~3 .. q-1
.scalar_loop:
    cmpq    %rsi, %rax          # compare j with q
    jge     .scalar_done
    # X[i][j] = X[i][j] + Y[i][k]*Z[k][j]
    movq    %r12, %rcx
    leaq    (%rcx,%rax,8), %rcx
    movsd   (%rcx), %xmm1
    movq    24(%rsp), %rdx      # Z start
    movq    %r11d, %r10
    imulq   %r15, %r10
    addq    %rdx, %r10
    leaq    (%r10,%rax,8), %rdx
    movsd   (%rdx), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%rcx)

    incq    %rax
    jmp     .scalar_loop

.scalar_done:
    incq    %r11
    jmp     .k_loop

.k_done:
    # next row
    incq    %rbp
    jmp     .row_loop

.done:
    addq    $40, %rsp           # remove stack saved args (5 pushes)
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .section .bss
    .align 8
A_ptr:   .quad 0
B_ptr:   .quad 0
F_ptr:   .quad 0
C_ptr:   .quad 0
D_ptr:   .quad 0
G_ptr:   .quad 0
