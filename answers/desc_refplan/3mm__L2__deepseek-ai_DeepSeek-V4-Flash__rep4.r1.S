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

    # Save the extra stack arguments after the 6 pushes (48 bytes)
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

    vzeroupper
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
#   rdi = p, rsi = q, rdx = r
#   rcx = Y, r8 = Z, r9 = X
# clobbers: rax, rbx, rbp, r10, r11, r12, r13, r14, r15, ymm0-ymm3
# ------------------------------------------------------------
matmul:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Store the arguments in callee-saved regs (to survive the inner loops)
    movq    %rdi, %rbx          # p
    movq    %rsi, %rbp          # q
    movq    %rdx, %r12          # r
    movq    %rcx, %r13          # Y
    movq    %r8,  %r14          # Z
    movq    %r9,  %r15          # X

    # r10 = q & ~3   (vector count)
    movq    %rbp, %r10
    andq    $-4, %r10

    # r11 = q*8 (row stride for X and Z)
    movq    %rbp, %r11
    shlq    $3, %r11

    # r9 = r*8 (row stride for Y)
    movq    %r12, %r9
    shlq    $3, %r9

    # Loop over i = 0..p-1
    xorl    %r8d, %r8d          # i = 0
.row_loop:
    cmpq    %rbx, %r8
    jge     .done

    # Compute row pointers
    # Xrow = X + i*r11
    movq    %r8, %rax
    imulq   %r11, %rax
    leaq    (%r15,%rax), %rdi    # X row
    # Yrow = Y + i*r9
    movq    %r8, %rax
    imulq   %r9, %rax
    leaq    (%r13,%rax), %rsi    # Y row

    # Zero row of X: for j=0..q-1
    xorl    %ecx, %ecx
.zero_loop:
    cmpq    %rbp, %rcx
    jge     .zero_done
    movq    $0, (%rdi,%rcx,8)
    incq    %rcx
    jmp     .zero_loop
.zero_done:

    # k loop: k=0..r-1
    xorl    %ecx, %ecx          # k
.k_loop:
    cmpq    %r12, %rcx
    jge     .k_done

    # Broadcast Yrow[k]
    vbroadcastsd (%rsi,%rcx,8), %ymm0

    # Zrow = Z + k*r11
    movq    %rcx, %rax
    imulq   %r11, %rax
    leaq    (%r14,%rax), %rdx    # Z row

    # vector part: j=0..(q&~3)-1 step 4
    xorl    %eax, %eax
.vec_loop:
    cmpq    %r10, %rax
    jge     .tail_start
    vmovupd (%rdx,%rax,8), %ymm2
    vmovupd (%rdi,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%rax,8)
    addq    $4, %rax
    jmp     .vec_loop

.tail_start:
    # scalar tail: j = q&~3 .. q-1
.tail_loop:
    cmpq    %rbp, %rax
    jge     .tail_done
    movsd   (%rdi,%rax,8), %xmm1
    movsd   (%rdx,%rax,8), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%rdi,%rax,8)
    incq    %rax
    jmp     .tail_loop
.tail_done:

    incq    %rcx                # k++
    jmp     .k_loop
.k_done:

    incq    %r8                 # i++
    jmp     .row_loop
.done:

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
