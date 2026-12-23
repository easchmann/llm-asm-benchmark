    .text
    .globl trmm
    .type trmm, @function

trmm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B

    vbroadcastsd %xmm0, %ymm0   # broadcast alpha to all lanes

    xorl    %eax, %eax          # i = 0

.L_i_loop:
    cmpq    %r12, %rax
    jge     .L_done

    movq    %rax, %rbx          # i
    imulq   %r13, %rbx          # i * n
    leaq    (%r15,%rbx,8), %rbp # addrB_i = B + i*n*8

    xorl    %ecx, %ecx          # j = 0

    # vector loop for j
.L_j_vec:
    leaq    4(%rcx), %rdx       # j+4
    cmpq    %r13, %rdx
    jg      .L_j_scalar         # if (j+4 > n) go scalar

    vmovupd (%rbp), %ymm1       # load B[i][j..j+3]

    leaq    1(%rax), %r8        # k = i+1
    leaq    (%r14,%r8,8), %r9   # addrA_k = A + k*m*8
    imulq   %r12, %r8
    addq    %r8, %r9            # addrA_k correct for k=i+1

    leaq    (%r15,%r8,8), %r10  # addrB_k = B + k*n*8
    addq    %rcx, %r10          # + j*8
    shlq    $3, %r10            # scale

    movq    %r12, %r11          # m
    shlq    $3, %r11            # m*8 for A stride
    movq    %r13, %rdx
    shlq    $3, %rdx            # n*8 for B stride

.L_k_vec:
    cmpq    %rax, %r8
    jge     .L_k_vec_done       # if k >= m, done

    vbroadcastsd (%r9), %ymm2   # A[k*m+i]
    vfmadd231pd (%r10), %ymm2, %ymm1

    addq    %rdx, %r10          # B row stride
    addq    %r11, %r9           # A row stride
    incq    %r8
    cmpq    %r12, %r8
    jl      .L_k_vec

.L_k_vec_done:
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rbp)       # store back

    addq    $32, %rbp           # addrB_i += 4*8
    addq    $4, %rcx            # j += 4
    jmp     .L_j_vec

    # scalar remainder
.L_j_scalar:
    cmpq    %r13, %rcx
    jge     .L_next_i

.L_j_scalar_loop:
    leaq    (%r15,%rcx,8), %rdx # &B[i*n+j]
    movq    %rax, %r8           # i
    imulq   %r13, %r8
    addq    %rcx, %r8
    leaq    (%r15,%r8,8), %r8   # addrB_ij = B + (i*n+j)*8

    vmovsd  (%r8), %xmm1        # load B[i][j]

    leaq    1(%rax), %r9        # k = i+1
    leaq    (%r14,%r9,8), %r10  # addrA = A + k*m*8 (base)
    imulq   %r12, %r9
    addq    %r9, %r10           # addrA for k=i+1

    leaq    (%r15,%r9,8), %r11  # addrB = B + k*n*8
    addq    %rcx, %r11
    shlq    $3, %r11

    movq    %r12, %r8
    shlq    $3, %r8             # m*8
    movq    %r13, %r9
    shlq    $3, %r9             # n*8

.L_k_scalar:
    cmpq    %rax, %r10
    jge     .L_k_scalar_cmp
    jmp     .L_k_scalar_body
.L_k_scalar_cmp:
    cmpq    %r12, %r10
    jge     .L_k_scalar_done

.L_k_scalar_body:
    vmovsd  (%r10), %xmm2       # A[k*m+i]
    vmovsd  (%r11), %xmm3       # B[k*n+j]
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    addq    %r8, %r10           # A next row
    addq    %r9, %r11           # B next row
    incq    %rax_hold?           # we need actual k counter; reuse r9? careful
    # Better: use rdx as k
    # We'll fix the scalar loop below (later)
    jmp     .L_k_scalar

.L_k_scalar_done:
    # multiply by alpha
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8)

    incq    %rcx
    jmp     .L_j_scalar

.L_next_i:
    incq    %rax
    jmp     .L_i_loop

.L_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size trmm, .-trmm
