    .globl mvt
    .text
    .type mvt, @function

mvt:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = x1
    movq    %rdx, %r14      # r14 = x2
    movq    %rcx, %r15      # r15 = y_1
    movq    %r8,  %rbx      # rbx = y_2
    movq    %r9,  %rbp      # rbp = A

    # Row stride in bytes
    leaq    0(,%r12,8), %r8     # r8 = n*8

    # ============ Phase 1: x1[i] += sum_j A[i*n+j] * y_1[j] ============
    xorq    %rax, %rax           # i = 0
.Lp1_i:
    cmpq    %rax, %r12
    jge     .Lp1_end

    # rdi = &A[i*n]
    leaq    0(,%rax,8), %rcx
    imulq   %r12, %rcx
    leaq    (%rbp,%rcx), %rdi

    # Accumulators
    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %xmm3, %xmm3, %xmm3

    # Vector part: 4 doubles per iteration
    movq    %r12, %rdx
    shrq    $2, %rdx             # rdx = n/4
    xorq    %rcx, %rcx           # byte offset
.Lp1_v:
    testq   %rdx, %rdx
    jle     .Lp1_s
    vmovupd (%rdi,%rcx),  %ymm1
    vmovupd (%r15,%rcx), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rcx
    decq    %rdx
    jmp     .Lp1_v

.Lp1_s:
    # Scalar remainder
    movq    %r12, %rdx
    andq    $3, %rdx             # rdx = n % 4
.Lp1_ss:
    testq   %rdx, %rdx
    jle     .Lp1_reduce
    vmovsd  (%rdi,%rcx),  %xmm1
    vmovsd  (%r15,%rcx), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    addq    $8, %rcx
    decq    %rdx
    jmp     .Lp1_ss

.Lp1_reduce:
    # Reduce ymm0 = [d,c,b,a] to scalar sum in xmm0[0]
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [d,c]
    vaddpd     %xmm1, %xmm0, %xmm0   # xmm0 = [b+d, a+c]
    # Add high element to low element
    vshufpd    $1, %xmm0, %xmm0, %xmm1  # xmm1[0] = xmm0[1] = a+c
    vaddsd     %xmm1, %xmm0, %xmm0      # xmm0[0] = (b+d)+(a+c) = a+b+c+d
    # Add scalar accumulator
    vaddsd     %xmm3, %xmm0, %xmm0
    # x1[i] += result
    vmovsd     (%r13,%rax,8), %xmm1
    vaddsd     %xmm0, %xmm1, %xmm1
    vmovsd     %xmm1, (%r13,%rax,8)

    incq    %rax
    jmp     .Lp1_i
.Lp1_end:

    # ============ Phase 2: x2[i] += sum_j A[j*n+i] * y_2[j] ============
    # Process 4 columns at a time (vector part)
    movq    %r12, %r11
    shrq    $2, %r11             # r11 = n/4 (number of column groups)

    xorq    %rax, %rax           # rax = group index
.Lp2_g:
    cmpq    %rax, %r11
    jge     .Lp2_rem

    # rdi = &A[0][rax*4] = A + rax*32
    movq    %rax, %rcx
    shlq    $5, %rcx
    leaq    (%rbp,%rcx), %rdi

    vpxor   %ymm0, %ymm0, %ymm0

    # For each row j = 0 to n-1
    xorq    %rdx, %rdx
.Lp2_j:
    cmpq    %rdx, %r12
    jge     .Lp2_jend
    vmovupd (%rdi), %ymm1
    vmovsd  (%rbx,%rdx,8), %xmm2
    vbroadcastsd %xmm2, %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    %r8, %rdi
    incq    %rdx
    jmp     .Lp2_j
.Lp2_jend:

    # x2[rax*4 .. rax*4+3] += ymm0
    movq    %rax, %rcx
    shlq    $5, %rcx
    vaddpd  (%r14,%rcx), %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%rcx)

    incq    %rax
    jmp     .Lp2_g

.Lp2_rem:
    # Remaining columns: (n/4)*4 through n-1, one at a time
    leaq    0(,%r11,4), %rax     # rax = (n/4)*4
.Lp2_col:
    cmpq    %rax, %r12
    jge     .Lp2_end

    # rdi = &A[0][rax] = A + rax*8
    leaq    0(,%rax,8), %rcx
    leaq    (%rbp,%rcx), %rdi

    vmovsd  (%r14,%rax,8), %xmm0   # accumulator = x2[rax]

    xorq    %rdx, %rdx
.Lp2_cj:
    cmpq    %rdx, %r12
    jge     .Lp2_cjend
    vmovsd  (%rdi), %xmm1
    vmovsd  (%rbx,%rdx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    %r8, %rdi
    incq    %rdx
    jmp     .Lp2_cj
.Lp2_cjend:

    vmovsd  %xmm0, (%r14,%rax,8)
    incq    %rax
    jmp     .Lp2_col

.Lp2_end:
    vzeroupper
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size mvt, .-mvt
