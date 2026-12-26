        .text
        .globl  mm3

# mm3: void mm3(long ni, long nj, long nk, long nl, long nm,
#               double *E, const double *A, const double *B,
#               double *F, const double *C, const double *D, double *G)
#
# G = (A*B) * (C*D)
# E and F are scratch for intermediate products.
#
# The code uses an internal non-callable subroutine 'matmul'
# which computes C = A * B for row-major double matrices:
#   A: m x k, B: k x n, C: m x n
# It is entered by jumping to .matmul with:
#   rdi = m, rsi = n, rdx = k, rcx = A, r8 = B, r9 = C
# Return address is in r11.

mm3:
        # Prologue: save callee-saved regs and set frame pointer
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $96, %rsp

        # Store register arguments in local stack area
        movq    %rdi, -8(%rbp)    # ni
        movq    %rsi, -16(%rbp)   # nj
        movq    %rdx, -24(%rbp)   # nk
        movq    %rcx, -32(%rbp)   # nl
        movq    %r8, -40(%rbp)    # nm
        movq    %r9, -48(%rbp)    # E

        # Stack arguments at [rbp+16]..[rbp+56]
        movq    16(%rbp), %rax    # A
        movq    %rax, -56(%rbp)
        movq    24(%rbp), %rax    # B
        movq    %rax, -64(%rbp)
        movq    32(%rbp), %rax    # F
        movq    %rax, -72(%rbp)
        movq    40(%rbp), %rax    # C
        movq    %rax, -80(%rbp)
        movq    48(%rbp), %rax    # D
        movq    %rax, -88(%rbp)
        movq    56(%rbp), %rax    # G
        movq    %rax, -96(%rbp)

        # Call 1: E = A * B     (ni x nk) * (nk x nj) -> ni x nj
        movq    -8(%rbp), %rdi   # m = ni
        movq    -16(%rbp), %rsi  # n = nj
        movq    -24(%rbp), %rdx  # k = nk
        movq    -56(%rbp), %rcx  # A
        movq    -64(%rbp), %r8   # B
        movq    -48(%rbp), %r9   # C = E
        leaq    .Lret1(%rip), %r11
        jmp     .matmul
.Lret1:

        # Call 2: F = C * D     (nj x nm) * (nm x nl) -> nj x nl
        movq    -16(%rbp), %rdi  # m = nj
        movq    -32(%rbp), %rsi  # n = nl
        movq    -40(%rbp), %rdx  # k = nm
        movq    -80(%rbp), %rcx  # A = C
        movq    -88(%rbp), %r8   # B = D
        movq    -72(%rbp), %r9   # C = F
        leaq    .Lret2(%rip), %r11
        jmp     .matmul
.Lret2:

        # Call 3: G = E * F     (ni x nj) * (nj x nl) -> ni x nl
        movq    -8(%rbp), %rdi   # m = ni
        movq    -32(%rbp), %rsi  # n = nl
        movq    -16(%rbp), %rdx  # k = nj
        movq    -48(%rbp), %rcx  # A = E
        movq    -72(%rbp), %r8   # B = F
        movq    -96(%rbp), %r9   # C = G
        leaq    .Lret3(%rip), %r11
        jmp     .matmul
.Lret3:

        # Epilogue
        vzeroupper
        addq    $96, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

# ----------------------------------------------------------------------
# Internal matmul subroutine (entered via jmp, returns via r11)
# ----------------------------------------------------------------------
        # Inputs: rdi=m, rsi=n, rdx=k, rcx=A, r8=B, r9=C
        # Preserves rbx, r12, r13, r14, r15 (callee-saved).
        # Return address is in r11 and is not clobbered.
.matmul:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # Move parameters to callee-saved regs
        movq    %rdi, %r12        # m
        movq    %rsi, %r13        # n
        movq    %rdx, %r14        # k
        movq    %rcx, %r15        # A
        movq    %r8, %rbx         # B
        # r9 already holds C

        xorq    %r10, %r10        # i = 0

.Li_loop:
        cmpq    %r12, %r10
        jge     .Ldone

        # Compute A_row_ptr = A + i*k
        movq    %r15, %rax
        movq    %r10, %rcx
        imulq   %r14, %rcx
        leaq    (%rax, %rcx, 8), %rsi   # rsi = A_row

        # Compute C_row_ptr = C + i*n
        movq    %r9, %rax
        movq    %r10, %rcx
        imulq   %r13, %rcx
        leaq    (%rax, %rcx, 8), %rcx   # rcx = C_row

        # Zero out C_row (entire n elements)
        vxorpd  %xmm0, %xmm0, %xmm0
        xorq    %rdx, %rdx
.Lzero:
        cmpq    %r13, %rdx
        jge     .Lzero_done
        movsd   %xmm0, (%rcx, %rdx, 8)
        incq    %rdx
        jmp     .Lzero
.Lzero_done:

        # p loop
        xorq    %rdi, %rdi        # p = 0
.Lp_loop:
        cmpq    %r14, %rdi
        jge     .Lnext_i

        # alpha = A_row[p]
        movsd   (%rsi, %rdi, 8), %xmm1
        vbroadcastsd %xmm1, %ymm1

        # B_row_ptr = B + p*n
        movq    %rbx, %rax
        movq    %rdi, %rdx
        imulq   %r13, %rdx
        leaq    (%rax, %rdx, 8), %r8   # r8 = B_row

        # j loop
        xorq    %rdx, %rdx        # j = 0
.Lj_loop:
        # Check if we can do 4 at once
        movq    %r13, %rax
        subq    %rdx, %rax
        cmpq    $4, %rax
        jl      .Ltail

        # Vector operation: C[j:j+3] += alpha * B[j:j+3]
        vmovupd (%r8, %rdx, 8), %ymm2
        vmovupd (%rcx, %rdx, 8), %ymm3
        vmulpd  %ymm2, %ymm1, %ymm4   # alpha * B
        vaddpd  %ymm4, %ymm3, %ymm3
        vmovupd %ymm3, (%rcx, %rdx, 8)

        addq    $4, %rdx
        jmp     .Lj_loop

.Ltail:
        # Handle remainder (0..3 elements)
        cmpq    %r13, %rdx
        jge     .Lnext_p

        movsd   (%r8, %rdx, 8), %xmm2
        mulsd   %xmm1, %xmm2
        addsd   (%rcx, %rdx, 8), %xmm2
        movsd   %xmm2, (%rcx, %rdx, 8)

        incq    %rdx
        jmp     .Ltail

.Lnext_p:
        incq    %rdi
        jmp     .Lp_loop

.Lnext_i:
        incq    %r10
        jmp     .Li_loop

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        jmp     *%r11

        .section .note.GNU-stack,"",@progbits
