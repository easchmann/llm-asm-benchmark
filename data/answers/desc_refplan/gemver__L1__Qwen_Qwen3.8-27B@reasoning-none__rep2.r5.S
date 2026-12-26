    .text
    .globl gemver
    .p2align 4

# void gemver(long n, double alpha, double beta, double *A, const double *u1,
#             const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Entry (System V):
#   rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
#   xmm0 = alpha, xmm1 = beta
#   Stack (from rsp+16): w at +8, x at +16, y at +24, z at +32 (after ret is pushed)
#   Actually in System V, arguments after 6 are on the stack:
#   w at [rsp+16+8] = [rsp+24]? Let me check.
#   
# System V ABI: 6 integer arguments in registers (rdi, rsi, rdx, rcx, r8, r9),
# 8 floating point arguments in XMM registers (xmm0-xmm7).
# The function has:
#   1. n (int) -> rdi
#   2. alpha (double) -> xmm0
#   3. beta (double) -> xmm1
#   4. A (double*) -> rsi
#   5. u1 (const double*) -> rdx
#   6. v1 (const double*) -> rcx
#   7. u2 (const double*) -> r8
#   8. v2 (const double*) -> r9
#   9. w (double*) -> stack
#   10. x (double*) -> stack
#   11. y (const double*) -> stack
#   12. z (const double*) -> stack
#
# So at entry, rsp points to the return address (pushed by caller).
# w is at rsp+8, x at rsp+16, y at rsp+24, z at rsp+32.

gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # After 7 pushes (56 bytes), the original stack arguments are at:
    # w:  56 + 8  = 64(%rsp)
    # x:  56 + 16 = 72(%rsp)
    # y:  56 + 24 = 80(%rsp)
    # z:  56 + 32 = 88(%rsp)
    movq    64(%rsp), %r10        # r10 = w
    movq    72(%rsp), %r11        # r11 = x
    movq    80(%rsp), %rbx        # rbx = y
    movq    88(%rsp), %r12        # r12 = z
    movq    %rdi, %r15            # r15 = n
    # Save alpha and beta from xmm0, xmm1 to stack
    movsd   %xmm0, 96(%rsp)       # save alpha
    movsd   %xmm1, 104(%rsp)      # save beta

    # ========================================================================
    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ========================================================================
    movq    %rsi, %r13            # r13 = A row pointer
    xorq    %r14, %r14            # r14 = i

.Lstep1_loop:
    cmpq    %r15, %r14
    jge     .Lstep1_done

    # Load u1[i], u2[i] and broadcast
    movsd   8*(%rdx,%r14), %xmm2
    vbroadcastsd %xmm2, %ymm2
    movsd   8*(%r8,%r14), %xmm3
    vbroadcastsd %xmm3, %ymm3

    xorq    %rax, %rax            # j = 0
.Lstep1_inner:
    leaq    4(%rax), %rcx
    cmpq    %r15, %rcx
    jae     .Lstep1_scalar
    vmovupd 8*(%r13,%rax), %ymm4
    vmovupd 8*(%rdx,%rax), %ymm5
    vmovupd 8*(%r9,%rax), %ymm6
    vmulpd  %ymm2, %ymm5, %ymm5
    vmulpd  %ymm3, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm6, %ymm4, %ymm4
    vmovupd %ymm4, 8*(%r13,%rax)
    addq    $4, %rax
    jmp     .Lstep1_inner

.Lstep1_scalar:
    cmpq    %r15, %rax
    jge     .Lstep1_next_row
    movsd   8*(%r13,%rax), %xmm4
    movsd   8*(%rdx,%rax), %xmm5
    movsd   8*(%r9,%rax), %xmm6
    mulsd   %xmm5, %xmm2
    addsd   %xmm2, %xmm4
    mulsd   %xmm6, %xmm3
    addsd   %xmm3, %xmm4
    movsd   %xmm4, 8*(%r13,%rax)
    addq    $1, %rax
    jmp     .Lstep1_scalar

.Lstep1_next_row:
    leaq    8*(%r13,%r15), %r13
    incq    %r14
    jmp     .Lstep1_loop
.Lstep1_done:

    # ========================================================================
    # Step 2: x[i] += beta * sum_j A[j][i]*y[j]  =>  x += beta * A^T * y
    # ========================================================================
    movq    %rsi, %r13
    xorq    %r14, %r14
    movsd   104(%rsp), %xmm1      # beta

.Lstep2_loop:
    cmpq    %r15, %r14
    jge     .Lstep2_done

    # t = beta * y[r], broadcast to ymm2
    movsd   8*(%rbx,%r14), %xmm2
    mulsd   %xmm1, %xmm2
    vbroadcastsd %xmm2, %ymm2

    xorq    %rax, %rax
.Lstep2_inner:
    leaq    4(%rax), %rcx
    cmpq    %r15, %rcx
    jae     .Lstep2_scalar
    vmovupd 8*(%r13,%rax), %ymm3
    vmovupd 8*(%r11,%rax), %ymm4
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, 8*(%r11,%rax)
    addq    $4, %rax
    jmp     .Lstep2_inner

.Lstep2_scalar:
    cmpq    %r15, %rax
    jge     .Lstep2_next_row
    movsd   8*(%r13,%rax), %xmm3
    movsd   8*(%r11,%rax), %xmm4
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm4
    movsd   %xmm4, 8*(%r11,%rax)
    addq    $1, %rax
    jmp     .Lstep2_scalar

.Lstep2_next_row:
    leaq    8*(%r13,%r15), %r13
    incq    %r14
    jmp     .Lstep2_loop
.Lstep2_done:

    # ========================================================================
    # Step 3: x[i] += z[i]
    # ========================================================================
    xorq    %rax, %rax
.Lstep3_inner:
    leaq    4(%rax), %rcx
    cmpq    %r15, %rcx
    jae     .Lstep3_scalar
    vmovupd 8*(%r11,%rax), %ymm4
    vmovupd 8*(%r12,%rax), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, 8*(%r11,%rax)
    addq    $4, %rax
    jmp     .Lstep3_inner

.Lstep3_scalar:
    cmpq    %r15, %rax
    jge     .Lstep3_done
    movsd   8*(%r11,%rax), %xmm4
    movsd   8*(%r12,%rax), %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, 8*(%r11,%rax)
    addq    $1, %rax
    jmp     .Lstep3_scalar
.Lstep3_done:

    # ========================================================================
    # Step 4: w[i] += alpha * sum_j A[i][j]*x[j]  =>  w += alpha * A * x
    # ========================================================================
    movq    %rsi, %r13
    xorq    %r14, %r14
    movsd   96(%rsp), %xmm0       # alpha

.Lstep4_loop:
    cmpq    %r15, %r14
    jge     .Lstep4_done

    # Accumulator ymm1 = 0
    vpxor   %ymm1, %ymm1, %ymm1

    xorq    %rax, %rax
.Lstep4_dot:
    leaq    4(%rax), %rcx
    cmpq    %r15, %rcx
    jae     .Lstep4_scalar
    vmovupd 8*(%r13,%rax), %ymm2
    vmovupd 8*(%r11,%rax), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $4, %rax
    jmp     .Lstep4_dot

.Lstep4_scalar:
    cmpq    %r15, %rax
    jge     .Lstep4_reduce
    movsd   8*(%r13,%rax), %xmm2
    movsd   8*(%r11,%rax), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    addq    $1, %rax
    jmp     .Lstep4_scalar

.Lstep4_reduce:
    # Reduce ymm1 (4 doubles) to a single scalar in xmm1
    vextractf128 $1, %ymm1, %xmm2
    # xmm1 = [a0, a1, ...], xmm2 = [a2, a3, ...]
    movapd  %xmm1, %xmm3
    unpckhpd %xmm2, %xmm3       # xmm3 = [a2, a3, a2, a3]? No...
    # Let me think about this more carefully.
    # xmm1 has [a0, a1], xmm2 has [a2, a3]
    # I want to add a0+a1+a2+a3
    # Move a1 to upper half: 
    movhlps %xmm1, %xmm1         # xmm1 = [a1, a1]
    addsd   %xmm1, %xmm1          # This doesn't work directly
    
    # Better approach:
    # xmm1 = [a0, a1], xmm2 = [a2, a3]
    # Add a0+a1: use unpckhpd or shuffle
    # Let's do: sum12 = a0+a1, sum34 = a2+a3, then sum = sum12+sum34
    movapd  %xmm1, %xmm3         # xmm3 = [a0, a1]
    shufpd  $1, %xmm1, %xmm3     # xmm3 = [a1, a0]? No, shufpd with imm 1: [1,0,1,0] -> [a1, a0, a1, a0]
    # Actually simpler: just add both halves
    addsd   %xmm1, %xmm2         # This adds a0+a2 and a1+a3 element-wise? No.
    
    # Let me restart the reduction properly:
    # xmm1 = [a0, a1], xmm2 = [a2, a3]
    # We want a0+a1+a2+a3
    # Step 1: s1 = a0+a1, s2 = a2+a3
    # Step 2: total = s1+s2
    movapd  %xmm1, %xmm3         # xmm3 = [a0, a1]
    movhlps %xmm3, %xmm3         # xmm3 = [a1, a1] -- this gives [a1, a1, a1, a1]? No
    # movhlps moves high to low, so xmm3 was [a0, a1, ?, ?], after movhlps it's [a1, a0, ?, ?]
    # That's not what I want.
    
    # Simplest: use horizontal add or just do it in scalar
    # Let me just extract and add:
    # total = a0 + a1 + a2 + a3
    movsd   0(%rsp), %xmm3       # Scratch space? No, let me use registers properly.
    
    # OK, proper horizontal sum of ymm1:
    # xmm1 = [a0, a1], xmm2 = [a2, a3] (from extract)
    # s01 = a0 + a1
    # s23 = a2 + a3
    # total = s01 + s23
    movapd  %xmm1, %xmm3
    unpcklpd %xmm1, %xmm3        # xmm3 = [a0, a1, a0, a1] -- not helpful
    
    # Let me just do scalar adds:
    # Extract a0, a1, a2, a3 and add
    # a0 is in xmm1 low
    # a1: movhlps or shuffle
    # This is getting complex. Let me use a different approach.
    
    # For the vector part, ymm1 = [a0, a1, a2, a3]
    # vextractf128 $0 -> xmm1 = [a0, a1]
    # vextractf128 $1 -> xmm2 = [a2, a3]
    # Now: 
    #   s01 = a0+a1: use addsd after putting a1 in lower
    #   Actually, let's just add all four:
    movapd  %xmm1, %xmm3         # xmm3 = [a0, a1]
    shufpd  $5, %xmm1, %xmm3     # xmm3 = [a1, a0, a1, a0] -> wait, shufpd $5 means [1,0,1,0]
    addsd   %xmm3, %xmm1         # xmm1 = [a0+a1, a1+a0, ...] so xmm1[0] = a0+a1
    addsd   %xmm2, %xmm2         # xmm2 = [a2+a3, ...] so xmm2[0] = a2+a3  
    # Wait, addsd only adds the low elements. So xmm2[0] becomes a2+a3? 
    # No, addsd %xmm2, %xmm2 adds xmm2[0]+xmm2[0] = 2*a2. That's wrong.
    
    # I need: s23 = a2+a3. xmm2 = [a2, a3]. 
    # Move a3 to low: shufpd or movhlps
    movhlps %xmm2, %xmm2         # xmm2 = [a3, a2, ...]
    addsd   %xmm2, %xmm2         # Now this would be 2*a3, still wrong
    
    # OK let me just be very explicit:
    # xmm1 = [a0, a1], xmm2 = [a2, a3]
    # I'll compute: sum = a0+a1+a2+a3 by doing:
    # xmm3 = a1 (extracted), xmm4 = a2 (extracted), then add all four scalars
    
    # Actually the cleanest way for 4 doubles:
    vextractf128 $0, %ymm1, %xmm1   # [a0, a1]
    vextractf128 $1, %ymm1, %xmm2   # [a2, a3]
    movapd    %xmm1, %xmm3           # xmm3 = [a0, a1]
    shufpd    $1, %xmm1, %xmm3       # xmm3 = [a1, a0, a1, a0]
    addsd     %xmm3, %xmm1           # xmm1[0] = a0+a1
    movapd    %xmm2, %xmm3           # xmm3 = [a2, a3]
    shufpd    $1, %xmm2, %xmm3       # xmm3 = [a3, a2, a3, a2]
    addsd     %xmm3, %xmm2           # xmm2[0] = a2+a3
    addsd     %xmm2, %xmm1           # xmm1[0] = (a0+a1)+(a2+a3) = total
    
    # Now xmm1[0] has the total dot product

    # w[i] += alpha * sum
    movsd   8*(%r10,%r14), %xmm4
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm4
    movsd   %xmm4, 8*(%r10,%r14)

    leaq    8*(%r13,%r15), %r13
    incq    %r14
    jmp     .Lstep4_loop
.Lstep4_done:

    vzeroupper
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
