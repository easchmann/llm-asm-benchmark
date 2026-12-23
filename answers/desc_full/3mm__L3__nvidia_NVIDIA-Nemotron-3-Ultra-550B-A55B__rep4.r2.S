.globl mm3
.type mm3, @function
mm3:
    # System V AMD64 calling convention:
    # RDI = ni, RSI = nj, RDX = nk, RCX = nl, R8 = nm, R9 = E
    # Stack (at entry): 8(%rsp)=A, 16(%rsp)=B, 24(%rsp)=F, 32(%rsp)=C, 40(%rsp)=D, 48(%rsp)=G

    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Allocate 32 bytes for temporaries (nl, nm, and two row pointers)
    subq    $32, %rsp

    # Save nl and nm from argument registers
    movq    %rcx, (%rsp)        # nl at 0(%rsp)
    movq    %r8, 8(%rsp)        # nm at 8(%rsp)

    # Load stack arguments (now at offsets 88,96,104,112,120,128 from current %rsp)
    movq    88(%rsp), %r14      # A
    movq    96(%rsp), %r15      # B
    movq    104(%rsp), %rbp     # F
    movq    112(%rsp), %rbx     # C
    movq    120(%rsp), %r12     # D
    movq    128(%rsp), %r13     # G

    # ------------------------------------------------------------------
    # Matmul 1: E = A * B   (ni x nk) * (nk x nj) -> (ni x nj)
    # ni=%rdi, nj=%rsi, nk=%rdx, A=%r14, B=%r15, E=%r9
    # Scratch: %rax=i, %r10=j, %rcx=k, %r8=A_val_ptr, %r11=B_val_ptr
    # Temporaries on stack: 16(%rsp)=A_row, 24(%rsp)=E_row_base

    xorq    %rax, %rax          # i = 0
.L_i1:
    # A_row = A + i * nk * 8
    movq    %rax, %r10
    imulq   %rdx, %r10
    leaq    (%r14, %r10, 8), %r10
    movq    %r10, 16(%rsp)      # save A_row

    # E_row_base = E + i * nj * 8
    movq    %rax, %r10
    imulq   %rsi, %r10
    leaq    (%r9, %r10, 8), %r10
    movq    %r10, 24(%rsp)      # save E_row_base

    xorq    %r10, %r10          # j = 0
.L_j1:
    # B_col_base = B + j * 8
    leaq    (%r15, %r10, 8), %r11   # B_val_ptr (initial)
    movq    16(%rsp), %r8           # A_val_ptr (initial)
    vxorpd  %xmm0, %xmm0, %xmm0     # sum = 0
    xorq    %rcx, %rcx              # k = 0
.L_k1:
    movsd   (%r8), %xmm1            # A[i*nk + k]
    movsd   (%r11), %xmm2           # B[k*nj + j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %r8                 # next A element (contiguous)
    leaq    (%r11, %rsi, 8), %r11   # next B element (stride nj*8)
    incq    %rcx
    cmpq    %rdx, %rcx
    jl      .L_k1

    # Store result: E[i*nj + j] = sum
    movq    24(%rsp), %r8           # E_row_base
    movsd   %xmm0, (%r8, %r10, 8)

    incq    %r10
    cmpq    %rsi, %r10
    jl      .L_j1

    incq    %rax
    cmpq    %rdi, %rax
    jl      .L_i1

    # ------------------------------------------------------------------
    # Matmul 2: F = C * D   (nj x nm) * (nm x nl) -> (nj x nl)
    # nj=%rsi, nm=8(%rsp), nl=(%rsp), C=%rbx, D=%r12, F=%rbp
    # Scratch: %rax=i, %r10=j, %rcx=k, %r8=C_val_ptr, %r11=D_val_ptr, %rdx=nl (for stride)
    # Temporaries on stack: 16(%rsp)=C_row, 24(%rsp)=F_row_base

    xorq    %rax, %rax          # i = 0
.L_i2:
    # C_row = C + i * nm * 8
    movq    8(%rsp), %r8        # nm
    movq    %rax, %r10
    imulq   %r8, %r10
    leaq    (%rbx, %r10, 8), %r10
    movq    %r10, 16(%rsp)      # save C_row

    # F_row_base = F + i * nl * 8
    movq    (%rsp), %r8         # nl
    movq    %rax, %r10
    imulq   %r8, %r10
    leaq    (%rbp, %r10, 8), %r10
    movq    %r10, 24(%rsp)      # save F_row_base

    xorq    %r10, %r10          # j = 0
.L_j2:
    # D_col_base = D + j * 8
    leaq    (%r12, %r10, 8), %r11   # D_val_ptr (initial)
    movq    16(%rsp), %r8           # C_val_ptr (initial)
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rcx, %rcx              # k = 0
.L_k2:
    movsd   (%r8), %xmm1
    movsd   (%r11), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %r8                 # next C element
    movq    (%rsp), %rdx            # nl
    leaq    (%r11, %rdx, 8), %r11   # next D element (stride nl*8)
    incq    %rcx
    cmpq    8(%rsp), %rcx           # compare with nm
    jl      .L_k2

    # Store result: F[i*nl + j] = sum
    movq    24(%rsp), %r8           # F_row_base
    movsd   %xmm0, (%r8, %r10, 8)

    incq    %r10
    cmpq    (%rsp), %r10            # compare with nl
    jl      .L_j2

    incq    %rax
    cmpq    %rsi, %rax              # compare with nj
    jl      .L_i2

    # ------------------------------------------------------------------
    # Matmul 3: G = E * F   (ni x nj) * (nj x nl) -> (ni x nl)
    # ni=%rdi, nj=%rsi, nl=(%rsp), E=%r9, F=%rbp, G=%r13
    # Scratch: %rax=i, %r10=j, %rcx=k, %r8=E_val_ptr, %r11=F_val_ptr, %rdx=nl (for stride)
    # Temporaries on stack: 16(%rsp)=E_row, 24(%rsp)=G_row_base

    xorq    %rax, %rax          # i = 0
.L_i3:
    # E_row = E + i * nj * 8
    movq    %rax, %r10
    imulq   %rsi, %r10
    leaq    (%r9, %r10, 8), %r10
    movq    %r10, 16(%rsp)      # save E_row

    # G_row_base = G + i * nl * 8
    movq    (%rsp), %r8         # nl
    movq    %rax, %r10
    imulq   %r8, %r10
    leaq    (%r13, %r10, 8), %r10
    movq    %r10, 24(%rsp)      # save G_row_base

    xorq    %r10, %r10          # j = 0
.L_j3:
    # F_col_base = F + j * 8
    leaq    (%rbp, %r10, 8), %r11   # F_val_ptr (initial)
    movq    16(%rsp), %r8           # E_val_ptr (initial)
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rcx, %rcx              # k = 0
.L_k3:
    movsd   (%r8), %xmm1
    movsd   (%r11), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %r8                 # next E element
    movq    (%rsp), %rdx            # nl
    leaq    (%r11, %rdx, 8), %r11   # next F element (stride nl*8)
    incq    %rcx
    cmpq    %rsi, %rcx              # compare with nj
    jl      .L_k3

    # Store result: G[i*nl + j] = sum
    movq    24(%rsp), %r8           # G_row_base
    movsd   %xmm0, (%r8, %r10, 8)

    incq    %r10
    cmpq    (%rsp), %r10            # compare with nl
    jl      .L_j3

    incq    %rax
    cmpq    %rdi, %rax
    jl      .L_i3

    # ------------------------------------------------------------------
    # Cleanup
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm3, .-mm3
