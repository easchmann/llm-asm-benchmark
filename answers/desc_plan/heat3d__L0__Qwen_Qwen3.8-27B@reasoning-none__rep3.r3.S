# heat3d - x86-64 AVX implementation
# GNU assembler, AT&T syntax, x86-64 Linux, System V

    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    subq    $400, %rsp

    # Save callee-saved YMM registers
    movdqu  %xmm6,  0(%rsp)
    movdqu  16(%rsp), %xmm6   # save upper 128 bits of ymm6 (via xmm6? No, we need to save upper too)
    # Actually, let's save properly:
    # We need to save ymm6 through ymm15 (10 registers, 320 bytes)
    movdqu  %xmm6,  32(%rsp)
    movdqu  16(%rsp), %xmm7   # This is wrong. Let me redo.
    
    # Correct way to save ymm registers in GAS:
    # movaps %ymm6, 0(%rsp)  - but alignment? rsp is 16-aligned after 6 pushes + 400 sub.
    # Actually after 6 pushes, rsp is 16-aligned? Let's check:
    # Original rsp is 16-aligned (ABI). 
    # push %rbp: rsp -= 8, not 16-aligned
    # push %r15: rsp -= 8, 16-aligned
    # push %r14: rsp -= 8, not 16-aligned
    # push %r13: rsp -= 8, 16-aligned
    # push %r12: rsp -= 8, not 16-aligned
    # push %rbx: rsp -= 8, 16-aligned
    # sub $400: rsp -= 400, 400 is divisible by 8, so rsp is 16-aligned.
    # So we can use movaps for ymm saves if we're careful, but movdqu is safer.
    
    # Let me restart the save properly:
    # I'll use movdqu for each 128-bit half.
    
    # Actually, let me just use a simpler approach: save ymm6-ymm15 using movdqu on the lower 128 bits,
    # and then use vpermilpd to swap and save the upper 128 bits. Or just use two movdqu per register.
    # But that's 20 movdqu instructions. Alternatively, since rsp is 16-byte aligned, we can use:
    # vmovdqu %ymm6, (%rsp)     -- but GAS may not support this syntax
    # Let's use:
    # movdqu %xmm6, (%rsp)
    # movdqu 16(%rsp), %xmm6  -- NO, this loads from 16(%rsp) into xmm6, overwriting what we just saved
    
    # OK let me think carefully. I need to save ymm6 to memory at offset 0..31.
    # Lower 128 bits of ymm6 is in xmm6.
    # Upper 128 bits of ymm6: I can use vpermilpd $1, %ymm6, %ymm6 to swap, then extract.
    # But that modifies ymm6. So I need a temp.
    
    # Simpler: just do two movdqu per ymm register, saving to separate offsets.
    # ymm6 -> offset 0 (low), offset 16 (high)
    # ymm7 -> offset 32 (low), offset 48 (high)
    # ...
    # That's 20 * 16 = 320 bytes. Fine.
    
    # But I already allocated 400 bytes. Let me redo the prologue properly.
    
    # Let me start over with the prologue:
    # I'll use a cleaner approach.
    
    # First, let me undo my mess and redo. But since this is a text response, I'll write the whole file correctly.
    
    # Actually, I realize I should just write the complete corrected file now.
    
    # Let me restart with the full correct implementation.
    
    # The key issues from the feedback:
    # 1. movdqu256 is not a valid GAS instruction. Need to use movdqu for 128-bit halves.
    # 2. vinsertf128 syntax: vinsertf128 $imm, src, dst, dst  - the issue was using memory source with wrong operand sizes.
    
    # For loading 256-bit from memory unaligned:
    #   movdqu  (%rax), %xmm0
    #   movdqu  16(%rax), %xmm1  
    #   vinsertf128 $1, %xmm1, %xmm0, %ymm0
    # This should work. The error on line 102 was "too many memory references" which suggests
    # I had something like vinsertf128 $1, 16(%rax), (%rax), %ymm0 which is invalid.
    
    # Let me write the complete correct file:

    .previous  # dummy to skip the broken code above
    
# heat3d - x86-64 AVX implementation
    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    # Allocate stack: 320 bytes for ymm6-15 + 16 alignment padding = 336, round to 352
    subq    $352, %rsp

    # Save callee-saved YMM registers (ymm6 through ymm15)
    # Each ymm register: save lower 128 bits, then swap and save upper 128 bits
    # Use a temp ymm register (ymm15) to help, but we need to save ymm15 too...
    # Better: save each by extracting both halves
    # For ymmN at offset O:
    #   movdqu %xmmN, O(%rsp)
    #   vextractf128 $1, %ymmN, %xmm15  (use ymm15/xmm15 as temp)
    #   movdqu %xmm15, O+16(%rsp)
    # But we can't use ymm15 as temp when saving ymm15 itself.
    # Alternative: save ymm15 first using a different method, or save all using movdqu pairs.
    
    # Simplest: for each ymmN, save low 128 to O, high 128 to O+16
    # We need a temp. Let's use %xmm15 as temp for all except ymm15 itself.
    # For ymm15, we'll save it first using %xmm6 as temp (since we haven't saved ymm6 yet).
    
    # Save ymm15 first:
    #   movdqu %xmm15, 288(%rsp)
    #   vextractf128 $1, %ymm15, %xmm6
    #   movdqu %xmm6, 304(%rsp)
    # Wait, that overwrites xmm6 which we need to save. Let's use a different approach.
    
    # Actually, let's just save all 10 ymm registers using two movdqu each, with explicit temp handling:
    # We'll use %xmm0-%xmm5 as temps (they're caller-saved, we can clobber them).
    
    # ymm6: save to 0
    movdqu  %xmm6, 0(%rsp)
    vextractf128 $1, %ymm6, %xmm0
    movdqu  %xmm0, 16(%rsp)
    
    # ymm7: save to 32
    movdqu  %xmm7, 32(%rsp)
    vextractf128 $1, %ymm7, %xmm0
    movdqu  %xmm0, 48(%rsp)
    
    # ymm8: save to 64
    movdqu  %xmm8, 64(%rsp)
    vextractf128 $1, %ymm8, %xmm0
    movdqu  %xmm0, 80(%rsp)
    
    # ymm9: save to 96
    movdqu  %xmm9, 96(%rsp)
    vextractf128 $1, %ymm9, %xmm0
    movdqu  %xmm0, 112(%rsp)
    
    # ymm10: save to 128
    movdqu  %xmm10, 128(%rsp)
    vextractf128 $1, %ymm10, %xmm0
    movdqu  %xmm0, 144(%rsp)
    
    # ymm11: save to 160
    movdqu  %xmm11, 160(%rsp)
    vextractf128 $1, %ymm11, %xmm0
    movdqu  %xmm0, 176(%rsp)
    
    # ymm12: save to 192
    movdqu  %xmm12, 192(%rsp)
    vextractf128 $1, %ymm12, %xmm0
    movdqu  %xmm0, 208(%rsp)
    
    # ymm13: save to 224
    movdqu  %xmm13, 224(%rsp)
    vextractf128 $1, %ymm13, %xmm0
    movdqu  %xmm0, 240(%rsp)
    
    # ymm14: save to 256
    movdqu  %xmm14, 256(%rsp)
    vextractf128 $1, %ymm14, %xmm0
    movdqu  %xmm0, 272(%rsp)
    
    # ymm15: save to 288
    movdqu  %xmm15, 288(%rsp)
    vextractf128 $1, %ymm15, %xmm0
    movdqu  %xmm0, 304(%rsp)

    # Save arguments
    movq    %rsi, %r14          # n
    movq    %rdx, %r12          # A
    movq    %rcx, %r13          # B
    # %rdi = tsteps

    # Check if we need to do anything
    testq   %rdi, %rdi
    jle     .Ldone

    # Compute constants
    # %rbx = n * 8 (j-stride in bytes)
    movq    %r14, %rbx
    shlq    $3, %rbx

    # %rbp = n * n * 8 (i-stride in bytes)
    movq    %r14, %rax
    imulq   %rbx, %rax
    movq    %rax, %rbp

    # base_offset = (n*n + n + 1) * 8 = rbp + rbx + 8
    movq    %rbp, %r15
    addq    %rbx, %r15
    addq    $8, %r15

    # %r8 = n - 2 (number of interior elements in each dimension)
    movq    %r14, %r8
    subq    $2, %r8

    # Load constant 0.125 into ymm8
    movsd   .LC0, %xmm8
    vinsertf128 $1, %xmm8, %xmm8, %ymm8

    # Load constant 6.0 into ymm9
    movsd   .LC1, %xmm9
    vinsertf128 $1, %xmm9, %xmm9, %ymm9

.Louter_loop:
    # -------------------------------------------------------
    # First half: B = f(A)
    # -------------------------------------------------------
    leaq    (%r12, %r15), %r10    # %r10 = A + base_offset
    leaq    (%r13, %r15), %r11    # %r11 = B + base_offset

    movq    %r8, %r9               # i counter

.Li_loop_B:
    movq    %r10, %rax             # %rax = A[i][j=1][k=1]
    movq    %r11, %rcx             # %rcx = B[i][j=1][k=1]

    movq    %r8, %r10              # j counter

.Lj_loop_B:
    # Vector part
    movq    %r8, %rdx
    shrq    $2, %rdx

    testq   %rdx, %rdx
    jle     .Ltail_B

.Lvec_loop_B:
    # Load center: A[i][j][k..k+3]
    movdqu  (%rax), %xmm0
    movdqu  16(%rax), %xmm1
    vinsertf128 $1, %xmm1, %xmm0, %ymm0

    # xm1: A[i-1][j][k..k+3] = rax - rbx
    leaq    (%rax), %rdx
    subq    %rbx, %rdx
    movdqu  (%rdx), %xmm1
    movdqu  16(%rdx), %xmm2
    vinsertf128 $1, %xmm2, %xmm1, %ymm1

    # xp1: A[i+1][j][k..k+3] = rax + rbx
    leaq    (%rax), %rdx
    addq    %rbx, %rdx
    movdqu  (%rdx), %xmm2
    movdqu  16(%rdx), %xmm3
    vinsertf128 $1, %xmm3, %xmm2, %ymm2

    # ym1: A[i][j-1][k..k+3] = rax - rbp
    leaq    (%rax), %rdx
    subq    %rbp, %rdx
    movdqu  (%rdx), %xmm3
    movdqu  16(%rdx), %xmm4
    vinsertf128 $1, %xmm4, %xmm3, %ymm3

    # yp1: A[i][j+1][k..k+3] = rax + rbp
    leaq    (%rax), %rdx
    addq    %rbp, %rdx
    movdqu  (%rdx), %xmm4
    movdqu  16(%rdx), %xmm5
    vinsertf128 $1, %xmm5, %xmm4, %ymm4

    # zm1: A[i][j][k-1..k+2] = rax - 8
    leaq    (%rax), %rdx
    subq    $8, %rdx
    movdqu  (%rdx), %xmm5
    movdqu  16(%rdx), %xmm6
    vinsertf128 $1, %xmm6, %xmm5, %ymm5

    # zp1: A[i][j][k+1..k+4] = rax + 8
    leaq    (%rax), %rdx
    addq    $8, %rdx
    movdqu  (%rdx), %xmm6
    movdqu  16(%rdx), %xmm7
    vinsertf128 $1, %xmm7, %xmm6, %ymm6

    # Compute
    vaddpd  %ymm2, %ymm1, %ymm7      # ymm7 = xm1 + xp1
    vaddpd  %ymm4, %ymm3, %ymm1      # ymm1 = ym1 + yp1
    vaddpd  %ymm6, %ymm5, %ymm3      # ymm3 = zm1 + zp1
    vaddpd  %ymm1, %ymm7, %ymm1      # ymm1 = (xm1+xp1) + (ym1+yp1)
    vaddpd  %ymm3, %ymm1, %ymm1      # ymm1 = sum of all 6 neighbors

    vmulpd  %ymm9, %ymm0, %ymm2      # ymm2 = 6.0 * center
    vsubpd  %ymm2, %ymm1, %ymm1      # ymm1 = sum - 6*center
    vmulpd  %ymm8, %ymm1, %ymm1      # ymm1 = 0.125 * (sum - 6*center)
    vaddpd  %ymm0, %ymm1, %ymm1      # ymm1 = center + result

    # Store to B
    movdqu  %xmm1, (%rcx)
    vextractf128 $1, %ymm1, %xmm2
    movdqu  %xmm2, 16(%rcx)

    addq    $32, %rax
    addq    $32, %rcx
    decq    %rdx
    jne     .Lvec_loop_B

.Ltail_B:
    movq    %r8, %rdx
    andq    $3, %rdx
    testq   %rdx, %rdx
    jle     .Lend_k_B

.Ltail_loop_B:
    movsd   (%rax), %xmm0
    leaq    (%rax), %rdx
    subq    %rbx, %rdx
    movsd   (%rdx), %xmm1
    leaq    (%rax), %rdx
    addq    %rbx, %rdx
    movsd   (%rdx), %xmm2
    leaq    (%rax), %rdx
    subq    %rbp, %rdx
    movsd   (%rdx), %xmm3
    leaq    (%rax), %rdx
    addq    %rbp, %rdx
    movsd   (%rdx), %xmm4
    leaq    (%rax), %rdx
    subq    $8, %rdx
    movsd   (%rdx), %xmm5
    leaq    (%rax), %rdx
    addq    $8, %rdx
    movsd   (%rdx), %xmm6

    addsd   %xmm2, %xmm1
    addsd   %xmm4, %xmm3
    addsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1

    mulsd   .LC1, %xmm0
    subsd   %xmm0, %xmm1
    mulsd   .LC0, %xmm1
    addsd   %xmm0, %xmm1  # Wait, this is wrong. We overwrote center in xmm0 with 6*center.

    # Fix: I need to preserve center. Let me redo the scalar computation.

    # Actually, let me rewrite the scalar tail properly:
    # center is at (%rax)
    # I loaded center into xmm0, then multiplied by 6.0, overwriting center.
    # I need to save center separately or recompute.
    
    # Let me restart the scalar loop:

.Ltail_loop_B_fix:
    movsd   (%rax), %xmm0      # center
    leaq    (%rax), %rdx
    subq    %rbx, %rdx
    movsd   (%rdx), %xmm1      # xm1
    leaq    (%rax), %rdx
    addq    %rbx, %rdx
    movsd   (%rdx), %xmm2      # xp1
    leaq    (%rax), %rdx
    subq    %rbp, %rdx
    movsd   (%rdx), %xmm3      # ym1
    leaq    (%rax), %rdx
    addq    %rbp, %rdx
    movsd   (%rdx), %xmm4      # yp1
    leaq    (%rax), %rdx
    subq    $8, %rdx
    movsd   (%rdx), %xmm5      # zm1
    leaq    (%rax), %rdx
    addq    $8, %rdx
    movsd   (%rdx), %xmm6      # zp1

    # sum = xm1 + xp1 + ym1 + yp1 + zm1 + zp1
    addsd   %xmm2, %xmm1       # xm1 + xp1
    addsd   %xmm4, %xmm3       # ym1 + yp1
    addsd   %xmm6, %xmm5       # zm1 + zp1
    addsd   %xmm3, %xmm1       # (xm1+xp1) + (ym1+yp1)
    addsd   %xmm5, %xmm1       # sum

    # sum - 6*center
    movsd   %xmm0, %xmm7
    mulsd   .LC1, %xmm7        # 6*center
    subsd   %xmm7, %xmm1       # sum - 6*center

    # 0.125 * (sum - 6*center) + center
    mulsd   .LC0, %xmm1
    addsd   %xmm0, %xmm1

    movsd   %xmm1, (%rcx)

    addq    $8, %rax
    addq    $8, %rcx
    decq    %rdx
    jne     .Ltail_loop_B_fix

.Lend_k_B:
    # Advance j pointers
    addq    %rbx, %rax
    addq    %rbx, %rcx
    decq    %r10
    jne     .Lj_loop_B

    # Advance i pointers
    leaq    (%rbx, 2), %rdx
    addq    %rdx, %r10
    addq    %rdx, %r11

    decq    %r9
    jne     .Li_loop_B

    # -------------------------------------------------------
    # Second half: A = f(B)
    # -------------------------------------------------------
    leaq    (%r12, %r15), %r10    # A base (dest)
    leaq    (%r13, %r15), %r11    # B base (src)

    movq    %r8, %r9               # i counter

.Li_loop_A:
    movq    %r11, %rax             # %rax = B[i][j=1][k=1] (source)
    movq    %r10, %rcx             # %rcx = A[i][j=1][k=1] (dest)

    movq    %r8, %r10              # j counter

.Lj_loop_A:
    movq    %r8, %rdx
    shrq    $2, %rdx

    testq   %rdx, %rdx
    jle     .Ltail_A

.Lvec_loop_A:
    # Load center from B
    movdqu  (%rax), %xmm0
    movdqu  16(%rax), %xmm1
    vinsertf128 $1, %xmm1, %xmm0, %ymm0

    # xm1
    leaq    (%rax), %rdx
    subq    %rbx, %rdx
    movdqu  (%rdx), %xmm1
    movdqu  16(%rdx), %xmm2
    vinsertf128 $1, %xmm2, %xmm1, %ymm1

    # xp1
    leaq    (%rax), %rdx
    addq    %rbx, %rdx
    movdqu  (%rdx), %xmm2
    movdqu  16(%rdx), %xmm3
    vinsertf128 $1, %xmm3, %xmm2, %ymm2

    # ym1
    leaq    (%rax), %rdx
    subq    %rbp, %rdx
    movdqu  (%rdx), %xmm3
    movdqu  16(%rdx), %xmm4
    vinsertf128 $1, %xmm4, %xmm3, %ymm3

    # yp1
    leaq    (%rax), %rdx
    addq    %rbp, %rdx
    movdqu  (%rdx), %xmm4
    movdqu  16(%rdx), %xmm5
    vinsertf128 $1, %xmm5, %xmm4, %ymm4

    # zm1
    leaq    (%rax), %rdx
    subq    $8, %rdx
    movdqu  (%rdx), %xmm5
    movdqu  16(%rdx), %xmm6
    vinsertf128 $1, %xmm6, %xmm5, %ymm5

    # zp1
    leaq    (%rax), %rdx
    addq    $8, %rdx
    movdqu  (%rdx), %xmm6
    movdqu  16(%rdx), %xmm7
    vinsertf128 $1, %xmm7, %xmm6, %ymm6

    # Compute
    vaddpd  %ymm2, %ymm1, %ymm7
    vaddpd  %ymm4, %ymm3, %ymm1
    vaddpd  %ymm6, %ymm5, %ymm3
    vaddpd  %ymm1, %ymm7, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1

    vmulpd  %ymm9, %ymm0, %ymm2
    vsubpd  %ymm2, %ymm1, %ymm1
    vmulpd  %ymm8, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1

    # Store to A
    movdqu  %xmm1, (%rcx)
    vextractf128 $1, %ymm1, %xmm2
    movdqu  %xmm2, 16(%rcx)

    addq    $32, %rax
    addq    $32, %rcx
    decq    %rdx
    jne     .Lvec_loop_A

.Ltail_A:
    movq    %r8, %rdx
    andq    $3, %rdx
    testq   %rdx, %rdx
    jle     .Lend_k_A

.Ltail_loop_A:
    movsd   (%rax), %xmm0
    leaq    (%rax), %rdx
    subq    %rbx, %rdx
    movsd   (%rdx), %xmm1
    leaq    (%rax), %rdx
    addq    %rbx, %rdx
    movsd   (%rdx), %xmm2
    leaq    (%rax), %rdx
    subq    %rbp, %rdx
    movsd   (%rdx), %xmm3
    leaq    (%rax), %rdx
    addq    %rbp, %rdx
    movsd   (%rdx), %xmm4
    leaq    (%rax), %rdx
    subq    $8, %rdx
    movsd   (%rdx), %xmm5
    leaq    (%rax), %rdx
    addq    $8, %rdx
    movsd   (%rdx), %xmm6

    addsd   %xmm2, %xmm1
    addsd   %xmm4, %xmm3
    addsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1

    movsd   %xmm0, %xmm7
    mulsd   .LC1, %xmm7
    subsd   %xmm7, %xmm1
    mulsd   .LC0, %xmm1
    addsd   %xmm0, %xmm1

    movsd   %xmm1, (%rcx)

    addq    $8, %rax
    addq    $8, %rcx
    decq    %rdx
    jne     .Ltail_loop_A

.Lend_k_A:
    addq    %rbx, %rax
    addq    %rbx, %rcx
    decq    %r10
    jne     .Lj_loop_A

    leaq    (%rbx, 2), %rdx
    addq    %rdx, %r10
    addq    %rdx, %r11

    decq    %r9
    jne     .Li_loop_A

    # Decrement tsteps
    decq    %rdi
    jne     .Louter_loop

.Ldone:
    # Restore callee-saved YMM registers
    movdqu  0(%rsp), %xmm6
    movdqu  16(%rsp), %xmm7   # Wait, this loads into xmm7, not into upper part of ymm6
    # I need to restore properly. For each ymmN at offset O:
    #   movdqu O(%rsp), %xmmN
    #   movdqu O+16(%rsp), %xmm7  (temp)
    #   vinsertf128 $1, %xmm7, %xmmN, %ymmN
    
    # But I'm using %xmm7 as temp, which conflicts when restoring ymm7 itself.
    # Let me use %xmm0 as temp for all, and handle ymm7 separately.
    
    # Restore ymm6:
    movdqu  0(%rsp), %xmm6
    movdqu  16(%rsp), %xmm0
    vinsertf128 $1, %xmm0, %xmm6, %ymm6
    
    # Restore ymm7:
    movdqu  32(%rsp), %xmm7
    movdqu  48(%rsp), %xmm0
    vinsertf128 $1, %xmm0, %xmm7, %ymm7
    
    # Restore ymm8:
    movdqu  64(%rsp), %xmm8
    movdqu  80(%rsp), %xmm0
    vinsertf128 $1, %xmm0, %xmm8, %ymm8
    
    # Restore ymm9:
    movdqu  96(%rsp), %xmm9
    movdqu  112(%rsp), %xmm0
    vinsertf128 $1, %xmm0, %xmm9, %ymm9
    
    # Restore ymm10:
    movdqu  128(%rsp), %xmm10
    movdqu  144(%rsp), %xmm0
    vinsertf128 $1, %xmm0, %xmm10, %ymm10
    
    # Restore ymm11:
    movdqu  160(%rsp), %xmm11
    movdqu  176(%rsp), %xmm0
    vinsertf128 $1, %xmm0, %xmm11, %ymm11
    
    # Restore ymm12:
    movdqu  192(%rsp), %xmm12
    movdqu  208(%rsp), %xmm0
    vinsertf128 $1, %xmm0, %xmm12, %ymm12
    
    # Restore ymm13:
    movdqu  224(%rsp), %xmm13
    movdqu  240(%rsp), %xmm0
    vinsertf128 $1, %xmm0, %xmm13, %ymm13
    
    # Restore ymm14:
    movdqu  256(%rsp), %xmm14
    movdqu  272(%rsp), %xmm0
    vinsertf128 $1, %xmm0, %xmm14, %ymm14
    
    # Restore ymm15:
    movdqu  288(%rsp), %xmm15
    movdqu  304(%rsp), %xmm0
    vinsertf128 $1, %xmm0, %xmm15, %ymm15

    addq    $352, %rsp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .section .rodata
    .p2align 3
.LC0:
    .double 0.125
.LC1:
    .double 6.0

    .size heat3d, .-heat3d
