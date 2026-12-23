.text
.globl atax
.type atax, @function

atax:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    movq %rdi, %r12      # r12 = m
    movq %rsi, %r13      # r13 = n
    movq %rdx, %r14      # r14 = A
    movq %rcx, %r15      # r15 = x
    # r8 = y
    # r9 = tmp

    # Zero y: store n zero qwords
    movq %r13, %rcx
    movq %r8, %rdi
    xorl %eax, %eax
    rep stosq

    # Outer loop: for i = 0 to m-1
    xorl %ebx, %ebx

.outer:
    cmpq %r12, %rbx
    jge .done

    # row_ptr = A + i * n * 8
    movq %r13, %rax
    imulq %rbx, %rax
    salq $3, %rax
    addq %r14, %rax          # rax = &A[i][0]

    # === Step 1: tmp[i] = dot(A[i], x) ===
    vxorpd %ymm0, %ymm0, %ymm0
    movq %r13, %r11          # r11 = n (remaining)
    movq %r15, %rcx          # rcx = &x[0]

.dp_vec:
    cmpq $8, %r11
    jl  .dp_scalar
    vmovupd (%rax), %ymm1
    vmovupd (%rcx), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq $64, %rax
    addq $64, %rcx
    subq $8, %r11
    jmp  .dp_vec

.dp_scalar:
    jz  .dp_reduce
.dp_s:
    decq %r11
    js  .dp_reduce
    movsd (%rax), %xmm1
    movsd (%rcx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rax
    addq $8, %rcx
    jmp  .dp_s

.dp_reduce:
    # Reduce 8 lanes of ymm0 to a single scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1    # xmm1 = upper 4 doubles [e, f, g, h]
    addpd   %xmm1, %xmm0             # [a+e, b+f, c+g, d+h]
    shufpd  $0xB, %xmm0, %xmm1      # [b+f, a+e, d+h, c+g]
    addpd   %xmm1, %xmm0             # [a+b+e+f, a+b+e+f, c+d+g+h, c+d+g+h]
    movhlps %xmm0, %xmm1             # [c+d+g+h, c+d+g+h, ...]
    addsd   %xmm1, %xmm0             # xmm0[0] = total sum

    # Store result to tmp[i]
    movq %rbx, %rax
    salq $3, %rax
    addq %r9, %rax
    movsd %xmm0, (%rax)

    # === Step 2: y[j] += A[i][j] * tmp[i] for j = 0..n-1 ===
    # Recompute row pointer
    movq %r13, %rax
    imulq %rbx, %rax
    salq $3, %rax
    addq %r14, %rax          # rax = &A[i][0]

    # Load tmp[i] and broadcast to all lanes
    movq %rbx, %rcx
    salq $3, %rcx
    addq %r9, %rcx
    vmovsd (%rcx), %xmm1
    vbroadcastsd %xmm1, %ymm1

    movq %r8, %rsi           # rsi = &y[0]
    movq %r13, %r11          # r11 = n

.sc_vec:
    cmpq $8, %r11
    jl  .sc_scalar
    vmovupd (%rax), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%rsi), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rsi)
    addq $64, %rax
    addq $64, %rsi
    subq $8, %r11
    jmp  .sc_vec

.sc_scalar:
    jz  .sc_done
.sc_s:
    decq %r11
    js  .sc_done
    movsd (%rax), %xmm2
    mulsd %xmm1, %xmm2
    addsd (%rsi), %xmm2
    movsd %xmm2, (%rsi)
    addq $8, %rax
    addq $8, %rsi
    jmp  .sc_s

.sc_done:
    incq %rbx
    jmp .outer

.done:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size atax, .-atax
