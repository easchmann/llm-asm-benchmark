# scal(long n, double a, double *x)
# x[i] *= a  for i in [0, n)
# System V AMD64: rdi = n, xmm0 = a, rsi = x

    .text
    .globl scal
    .type scal, @function
scal:
    # No stack frame needed (leaf function, no callee-saved regs used)
    
    # Broadcast a to all 4 lanes of xmm1
    # Use unpcklpd to duplicate a into both halves, then shufpd to get 4 copies
    movapd  %xmm0, %xmm1        # xmm1 = (a, 0)
    unpcklpd %xmm0, %xmm1       # xmm1 = (a, a)
    movapd  %xmm1, %xmm2        # xmm2 = (a, a)
    shufpd  $0x00, %xmm1, %xmm2 # xmm2 = (a, a, a, a) - wait, this isn't quite right
    
    # Actually, let's just duplicate into the upper 128 bits using AVX
    vbroadcastsd %xmm0, %ymm1   # Broadcast a to all 4 doubles in ymm1 (AVX)
    
    # Main vector loop: process 4 doubles at a time
    movq    %rdi, %rcx          # rcx = n
    movq    %rsi, %rdx          # rdx = x pointer
    
    movq    %rcx, %rax
    shrq    $2, %rax            # rax = n / 4
    testq   %rax, %rax
    jz      .Lscalar_tail
    
.Lvector_loop:
    vmovupd (%rdx), %ymm2       # load 4 doubles
    vmulpd  %ymm1, %ymm2, %ymm2 # multiply all 4 by a
    vmovupd %ymm2, (%rdx)       # store back
    addq    $32, %rdx           # advance 4 doubles
    decq    %rax
    jnz     .Lvector_loop
    vzeroupper                  # Clear upper YMM bits for correctness
    
.Lscalar_tail:
    # Handle remaining 0..3 elements (n % 4)
    andq    $3, %rcx
    jz      .Ldone
    
.Ltail_loop:
    movsd   (%rdx), %xmm2
    mulsd   %xmm0, %xmm2        # multiply scalar by a (xmm0 holds original a)
    movsd   %xmm2, (%rdx)
    addq    $8, %rdx
    decq    %rcx
    jnz     .Ltail_loop
    
.Ldone:
    ret
.size scal, .-scal
