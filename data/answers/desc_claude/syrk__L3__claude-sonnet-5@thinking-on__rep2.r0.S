.globl syrk
.text
syrk:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    movq %rdi, %r8          # n
    movq %rsi, %r9          # m
    movq %rdx, %r12         # C base
    movq %rcx, %r13         # A base
    vmovapd %xmm0, %xmm15   # alpha
    vmovapd %xmm1, %xmm14   # beta

    xorq %rbx, %rbx         # i = 0
    movq %r13, %r14         # row_i_A = A + i*m   (starts at A)
    movq %r12, %r15         # row_i_C = C + i*n   (starts at C)

outer_loop:
    cmp %r8, %rbx            # i vs n
    jge end_outer

    movq %r13, %rax          # row_j_A = A + j*m  (starts at A)
    movq %r15, %rdx          # c_ptr = &C[i*n + j] (starts at &C[i*n])
    xorq %rcx, %rcx          # j = 0

inner_loop:
    cmp %rbx, %rcx           # j vs i
    jg end_inner

    movq %r14, %r10          # p1 = row_i_A
    movq %rax, %r11          # p2 = row_j_A
    movq %r9, %rsi           # count = m
    vxorpd %ymm0, %ymm0, %ymm0

k_vec_loop:
    cmpq $4, %rsi
    jl k_vec_done
    vmovupd (%r10), %ymm1
    vmovupd (%r11), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    addq $32, %r10
    addq $32, %r11
    subq $4, %rsi
    jmp k_vec_loop
k_vec_done:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

k_scalar_loop:
    cmpq $0, %rsi
    je k_scalar_done
    vmovsd (%r10), %xmm1
    vmovsd (%r11), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addq $8, %r10
    addq $8, %r11
    decq %rsi
    jmp k_scalar_loop
k_scalar_done:

    vmulsd %xmm15, %xmm0, %xmm0   # alpha * dot
    vmovsd (%rdx), %xmm1
    vmulsd %xmm14, %xmm1, %xmm1   # beta * C[i][j]
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rdx)

    addq $8, %rdx                 # c_ptr++
    movq %r9, %rdi
    shlq $3, %rdi                 # m*8
    addq %rdi, %rax               # row_j_A += m
    incq %rcx
    jmp inner_loop

end_inner:
    incq %rbx
    movq %r9, %rdi
    shlq $3, %rdi
    addq %rdi, %r14                # row_i_A += m
    movq %r8, %rdi
    shlq $3, %rdi
    addq %rdi, %r15                # row_i_C += n
    jmp outer_loop

end_outer:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
