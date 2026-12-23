.section .text
.globl syrk
.type syrk, @function
syrk:
    pushq   %rbx
    vzeroupper

    # Save arguments in registers
    movq    %rdx, %r9          # r9 = C (base)
    movq    %rcx, %r8          # r8 = A (row i pointer, initially row 0)
    # rcx remains base A for row j pointer
    movq    %rsi, %rbx         # rbx = m
    andq    $-4, %rbx          # rbx = m & -4 (multiple of 4)
    xorq    %rdx, %rdx         # rdx = i = 0

outer_loop:
    movq    %rcx, %r10         # r10 = base A (row j pointer for j=0)
    xorq    %r11, %r11         # r11 = j = 0

inner_loop:
    # Dot product of row i (r8) and row j (r10)
    vxorpd  %ymm2, %ymm2, %ymm2    # zero vector accumulator
    xorq    %rax, %rax       # k = 0

vector_loop:
    vmovupd (%r8,%rax,8), %ymm3        # load 4 doubles from row i
    vmulpd  (%r10,%rax,8), %ymm3, %ymm3 # multiply with row j
    vaddpd  %ymm3, %ymm2, %ymm2        # accumulate
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      vector_loop

    # Reduce ymm2 (4 lanes) to scalar in xmm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2        # horizontal add -> sum in xmm2[0]

scalar_loop:
    cmpq    %rsi, %rax
    jge     end_dot
    vmovsd  (%r8,%rax,8), %xmm3
    vmulsd  (%r10,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rax
    jmp     scalar_loop

end_dot:
    # C[i][j] = beta * C[i][j] + alpha * dot
    vmovsd  (%r9,%r11,8), %xmm3   # load C[i][j]
    vmulsd  %xmm1, %xmm3, %xmm3   # beta * C
    vmulsd  %xmm0, %xmm2, %xmm2   # alpha * dot
    vaddsd  %xmm2, %xmm3, %xmm3   # result
    vmovsd  %xmm3, (%r9,%r11,8)   # store back

    # Next j
    leaq    (%r10,%rsi,8), %r10   # r10 += 8*m
    incq    %r11
    cmpq    %rdx, %r11
    jle     inner_loop

    # Next i
    leaq    (%r8,%rsi,8), %r8     # r8 += 8*m
    leaq    (%r9,%rdi,8), %r9     # r9 += 8*n
    incq    %rdx
    cmpq    %rdi, %rdx
    jl      outer_loop

    vzeroupper
    popq    %rbx
    ret

.size syrk, .-syrk
