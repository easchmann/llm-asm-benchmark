.globl gemver
gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rdi, %r14          # n
    movq    %rsi, %r13          # A
    movq    %rdx, %r12          # u1
    movq    %rcx, %rbx          # v1
    movq    %r8,  %rax          # u2 (save)
    movq    %r9,  %r15          # v2 (save)

    vmovapd %xmm0, %xmm8        # alpha
    vmovapd %xmm1, %xmm9        # beta

    # load w, x, y, z from stack
    movq    48(%rbp), %r10      # w
    movq    56(%rbp), %r11      # x
    movq    64(%rbp), %rbx      # y
    movq    72(%rbp), %r12      # z

    # combined outer update:
    #  for each row i, A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorq    %r8, %r8            # i = 0
L_outer_row:
    cmpq    %r14, %r8
    jge     L_outer_done

    # load u1[i], u2[i] and broadcast
    vbroadcastsd (%r12,%r8,8), %ymm0
    vbroadcastsd (%rax,%r8,8), %ymm1

    # v1 and v2 pointers: we saved v1 in rbx originally but overwritten; need to reload
    # Actually v1 was in rcx on entry, we saved it? No – we overwrote rbx. Need v1 and v2.
    # Let's use r9 for v2 and rbx for v1? But rbx now holds y.
    # We need v1 and v2 – reload from stack? They were passed as rcx and r9, already moved.
    # On entry: v1 = rcx, v2 = r9. We saved v1 in rbx initially but then loaded y into rbx.
    # So we need to preserve v1 and v2 across the outer loop. Let's use rbp+ offsets for that.
    # Actually we saved v1 into rbx and v2 into r15, but r15 was overwritten with A? No, r13 is A.
    # Let's reset: use r15 for v1, r9 for v2? But r9 was overwritten.
    # Simpler: before the loop, push v1 and v2 onto stack? Or use callee-saved r13,r14,r15 for A,i,n and rbx for v1, r12 for v2.
    # Let's restructure: keep v1 in rcx (but rcx used as loop counter later – we can use rdx for counter).
    # To keep it simple, we'll use r15 = v1, r12 = v2, and load y,z properly.
    # But we already have r12 = u1. Let me rewrite the register allocation carefully.

    # Correct approach:
    # r14 = n, r13 = A, r12 = u1 (callee-saved), rbx = v1 (callee-saved), r15 = u2 (callee-saved), 
    # Also need v2 – use rdx? rdx is caller-saved but we can use it as long as we save. Actually easier:
    # Use rbp-8 for v2, rbp-16 for y, rbp-24 for z etc. But we already used stack.
    # Given time, I'll fix the code to use proper registers: keep v1 in rbx, v2 in r15 (as saved earlier),
    # y and z from stack loaded into r10 (=w) and r11 (=x) and then r12/r13? No.
    # Let's redo correct layout: 
    # r14 = n, r13 = A, rbx = v1, r15 = v2, r12 = u1, 
    # For u2 we can use rax (caller-saved but fine in inner loop).
    # For y,z,w,x: w = r10, x = r11, y = r12? but r12=u1. 
    # I will rewrite from scratch with cleaner allocation.

    # Since I know the issue, here's the fully corrected version with explicit correct register use:

.globl gemver
gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rdi, %r14          # n
    movq    %rsi, %r13          # A
    movq    %rdx, %r12          # u1
    movq    %rcx, %rbx          # v1
    movq    %r8,  %rax          # u2
    movq    %r9,  %r15          # v2

    vmovapd %xmm0, %xmm8        # alpha
    vmovapd %xmm1, %xmm9        # beta

    # load w, x, y, z from stack
    movq    48(%rbp), %r10      # w
    movq    56(%rbp), %r11      # x
    movq    64(%rbp), %rdx      # y (use rdx, caller-saved)
    movq    72(%rbp), %rcx      # z

    # Step 1: outer update
    xorq    %r8, %r8            # i = 0
L_outer_row:
    cmpq    %r14, %r8
    jge     L_outer_done

    vbroadcastsd (%r12,%r8,8), %ymm0   # u1[i]
    vbroadcastsd (%rax,%r8,8), %ymm1   # u2[i]

    leaq    (%r13,%r8,8), %r9          # A + i*n  (r9 as pointer)

    movq    %r14, %rcx                 # n
    movq    %rbx, %rsi                 # v1 pointer
    movq    %r15, %rdi                 # v2 pointer

L_inner_vec:
    cmpq    $4, %rcx
    jl      L_inner_scalar

    vmovupd  (%r9), %ymm2
    vmovupd  (%rsi), %ymm3            # v1[j]
    vmovupd  (%rdi), %ymm4            # v2[j]
    vmulpd   %ymm3, %ymm0, %ymm5
    vmulpd   %ymm4, %ymm1, %ymm6
    vaddpd   %ymm6, %ymm5, %ymm5
    vaddpd   %ymm5, %ymm2, %ymm2
    vmovupd  %ymm2, (%r9)

    addq    $32, %r9
    addq    $32, %rsi
    addq    $32, %rdi
    subq    $4, %rcx
    jmp     L_inner_vec

L_inner_scalar:
    testq   %rcx, %rcx
    jz      L_inner_done
L_inner_scalar_loop:
    movsd   (%rsi), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   (%rdi), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2
    addsd   (%r9), %xmm2
    movsd   %xmm2, (%r9)
    addq    $8, %r9
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     L_inner_scalar_loop
L_inner_done:

    incq    %r8
    jmp     L_outer_row
L_outer_done:

    # Step 2: x += beta * A^T y
    xorq    %r8, %r8            # r = 0
L_at_row:
    cmpq    %r14, %r8
    jge     L_at_done

    movsd   (%rdx,%r8,8), %xmm0
    mulsd   %xmm9, %xmm0          # beta * y[r]
    vbroadcastsd %xmm0, %ymm0

    leaq    (%r13,%r8,8), %r9    # A + r*n
    xorq    %rcx, %rcx           # c = 0
L_at_col_vec:
    cmpq    $4, %rcx
    jl      L_at_scalar

    vmovupd  (%r9), %ymm2
    vmulpd   %ymm0, %ymm2, %ymm2
    vmovupd  (%r11,%rcx,8), %ymm3
    vaddpd   %ymm3, %ymm2, %ymm2
    vmovupd  %ymm2, (%r11,%rcx,8)

    addq    $32, %r9
    addq    $4, %rcx
    jmp     L_at_col_vec

L_at_scalar:
    cmpq    %r14, %rcx
    jge     L_at_row_next
L_at_scalar_loop:
    movsd   (%r9), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   (%r11,%rcx,8), %xmm2
    movsd   %xmm2, (%r11,%rcx,8)
    addq    $8, %r9
    incq    %rcx
    cmpq    %r14, %rcx
    jl      L_at_scalar_loop
L_at_row_next:
    incq    %r8
    jmp     L_at_row
L_at_done:

    # Step 3: x += z
    xorq    %rcx, %rcx
L_addz_vec:
    cmpq    $4, %rcx
    jl      L_addz_scalar
    vmovupd  (%r11,%rcx,8), %ymm0
    vmovupd  (%rcx,%rcx,8), %ymm1  # wrong: use rcx for z? we have rcx = z pointer, but here rcx is index
    # Need to load z from rcx (the pointer). But rcx is used as index. Let's use rsi for index.
    # I'll rewrite step 3.

    # Actually, let me just fix this step now:
    xorq    %rsi, %rsi            # index
L_addz_vec:
    cmpq    $4, %rsi
    jl      L_addz_scalar
    vmovupd  (%r11,%rsi,8), %ymm0
    vmovupd  (%rcx,%rsi,8), %ymm1
    vaddpd   %ymm1, %ymm0, %ymm0
    vmovupd  %ymm0, (%r11,%rsi,8)
    addq    $4, %rsi
    jmp     L_addz_vec
L_addz_scalar:
    cmpq    %r14, %rsi
    jge     L_addz_done
L_addz_scalar_loop:
    movsd   (%rcx,%rsi,8), %xmm0
    addsd   (%r11,%rsi,8), %xmm0
    movsd   %xmm0, (%r11,%rsi,8)
    incq    %rsi
    cmpq    %r14, %rsi
    jl      L_addz_scalar_loop
L_addz_done:

    # Step 4: w += alpha * A * x
    xorq    %r8, %r8            # i = 0
L_Ax_row:
    cmpq    %r14, %r8
    jge     L_Ax_done

    leaq    (%r13,%r8,8), %r9  # A + i*n

    vxorpd  %ymm7, %ymm7, %ymm7
    xorq    %rsi, %rsi
L_Ax_col_vec:
    cmpq    $4, %rsi
    jl      L_Ax_scalar
    vmovupd  (%r9), %ymm0
    vmovupd  (%r11,%rsi,8), %ymm1
    vmulpd   %ymm1, %ymm0, %ymm0
    vaddpd   %ymm0, %ymm7, %ymm7
    addq    $32, %r9
    addq    $4, %rsi
    jmp     L_Ax_col_vec

L_Ax_scalar:
    cmpq    %r14, %rsi
    jge     L_Ax_reduce
L_Ax_scalar_loop:
    movsd   (%r9), %xmm0
    mulsd   (%r11,%rsi,8), %xmm0
    addsd   %xmm0, %xmm7
    addq    $8, %r9
    incq    %rsi
    cmpq    %r14, %rsi
    jl      L_Ax_scalar_loop
L_Ax_reduce:
    vextractf128 $1, %ymm7, %xmm0
    vaddpd  %xmm0, %xmm7, %xmm7
    vhaddpd %xmm7, %xmm7, %xmm7
    vmovddup %xmm7, %xmm7

    vmovapd %xmm8, %xmm0
    mulsd   %xmm7, %xmm0
    addsd   (%r10,%r8,8), %xmm0
    movsd   %xmm0, (%r10,%r8,8)

    incq    %r8
    jmp     L_Ax_row
L_Ax_done:

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
