.globl atax
.type atax, @function

.text

atax:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    # on entry, all arguments are in registers.

    # --- Clear y (vector part) ---
    movq    %rsi, %r10          # r10 = j
    movq    %rsi, %r11
    andq    $-4, %r11           # r11 = n & ~3 (multiple of 4)
    xorl    %eax, %eax
    cmpq    %r11, %r10
    jge     2f
1:
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%r10,8)
    addq    $4, %r10
    cmpq    %r11, %r10
    jl      1b
2:
    # --- Clear y (scalar tail) ---
    cmpq    %rsi, %r10
    jge     4f
3:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%r10,8)
    incq    %r10
    cmpq    %rsi, %r10
    jl      3b
4:
    # --- Outer row loop ---
    movq    %r9, %r9           # tmp pointer, will advance by 8 each row
    movq    %rdx, %rdx         # A row pointer, will advance by 8*n each row
row_loop:
    # --- Compute dot product: tmp[i] = sum_j A[i][j] * x[j] ---
    xorl    %eax, %eax
    vxorpd  %ymm1, %ymm1, %ymm1   # partial sums (four lanes)
    cmpq    %r11, %rax
    jge     6f
5:
    vmovupd (%rdx,%rax,8), %ymm0
    vmovupd (%rcx,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm1, %ymm1
    addq    $4, %rax
    cmpq    %r11, %rax
    jl      5b
6:
    # Reduce four lanes to one scalar sum
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   # sum lower two
    vmovddup %xmm0, %xmm0         # duplicate lower double to both
    vmovsd  %xmm0, %xmm1, %xmm0   # but just keep the lower double
    # Now xmm0[0] = dot product
    # --- scalar dot part ---
    cmpq    %rsi, %rax
    jge     8f
7:
    vmovsd  (%rdx,%rax,8), %xmm2
    vmovsd  (%rcx,%rax,8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %rax
    cmpq    %rsi, %rax
    jl      7b
8:
    # Store tmp[i]
    vmovsd  %xmm0, (%r9)

    # --- Update y[j] += A[i][j] * tmp[i] ---
    vbroadcastsd (%r9), %ymm3   # broadcast s
    xorl    %eax, %eax
    cmpq    %r11, %rax
    jge     10f
9:
    vmovupd (%rdx,%rax,8), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd (%r8,%rax,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    cmpq    %r11, %rax
    jl      9b
10:
    # scalar tail for y update
    cmpq    %rsi, %rax
    jge     12f
11:
    vmovsd  (%rdx,%rax,8), %xmm1
    vmovsd  (%r9), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vmovsd  (%r8,%rax,8), %xmm0
    vaddsd  %xmm0, %xmm1, %xmm0
    vmovsd  %xmm0, (%r8,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      11b
12:
    # advance pointers
    leaq    (%rdx,%rsi,8), %rdx   # A += n*8
    addq    $8, %r9               # tmp++
    decq    %rdi
    jnz     row_loop

    vzeroupper
    ret
.size atax, .-atax
.section .note.GNU-stack,"",@progbits
