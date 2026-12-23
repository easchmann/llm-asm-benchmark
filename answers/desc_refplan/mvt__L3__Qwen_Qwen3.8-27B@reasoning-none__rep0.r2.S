    .globl mvt

    .text
    .p2align 4

mvt:
    # System V calling convention:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    # All are caller-saved, so we can use them freely, but we need to
    # preserve callee-saved registers if we use them.
    
    # Save callee-saved registers we'll use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %r9
    
    # Restore arguments from registers
    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = x1
    movq    %rdx, %r14          # r14 = x2
    movq    %rcx, %r15          # r15 = y_1
    # r8 = y_2, but r8 is caller-saved and not saved above. We need to be careful.
    # Actually, r8 and r9 are caller-saved per System V, so they are not preserved by callee.
    # But we can use them since we don't need to preserve them for the caller.
    # However, we pushed r9 above, so let's use a different approach.
    
    # Let me restart with a cleaner approach.
    # I'll save the necessary callee-saved registers and use caller-saved ones freely.
    
    # Actually, let me just save all the callee-saved registers we plan to use,
    # and use caller-saved registers (rax, rcx, rdx, rsi, rdi, r8-r11) freely.
    
    # The issue is that r12-r15 are callee-saved, so we must preserve them.
    # r8 and r9 are caller-saved, so we don't need to preserve them.
    
    # Let me pop what we pushed and start over.
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    
    # Now save only what we need. We'll use rbx, r12, r13, r14, r15, r10, r11.
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    
    # Assign:
    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = x1
    movq    %rdx, %r14          # r14 = x2
    movq    %rcx, %r15          # r15 = y_1
    movq    %r8, %rbx           # rbx = y_2
    movq    %r9, %r11           # r11 = A base
    
    # r10 will be used for n_vec (n & ~3)
    # We'll use rdi, rsi, rdx, rcx as loop variables (caller-saved, safe to modify)
    
    # n_vec = n & ~3
    movq    %r12, %r10
    andq    $-4, %r10
    
    # If n < 4, n_vec = 0, we go all scalar
    cmpq    $4, %r12
    jl      .Lall_scalar
    
    # Row loop: i from 0 to n-1
    xorl    %esi, %esi          # rsi = i = 0
    
.Lrow_loop:
    # i = rsi, A row base = r11 + 8*i*n
    # But we can advance a row pointer instead. Let me use rdx as row offset.
    # Actually, let's compute the row start as r11 + 8*rdi*r12 where rdi = i.
    # But that requires a multiply each iteration. Better to keep a running pointer.
    
    # Let me use rcx as the current row pointer into A.
    # Initialize before the loop.
    
    # I need to restructure. Let me use a different approach.
    # I'll compute row pointer as r11 + 8*i*n at the start of each iteration.
    
    # Actually, let's just compute it. n is in r12, i is in rsi.
    # row_base = r11 + 8*rdi*r12... but we need 64-bit multiply.
    # movq %rsi, %rax
    # imulq %r12, %rax
    # addq %r11, %rax  -> rax = &A[i][0]
    
    # Let's do that.
    
    # Clear dot product accumulator
    vpxorq  %ymm2, %ymm2, %ymm2
    
    # Load y_2[i] and broadcast
    vmovsd  (%rbx, %rsi, 8), %xmm3
    vbroadcastss %xmm3, %ymm3
    
    # Compute row base
    movq    %rsi, %rax
    imulq   %r12, %rax
    leaq    (%r11, %rax, 8), %rax   # rax = &A[i][0]
    
    # Vector inner loop if n_vec > 0
    xorl    %edi, %edi          # rdi = j = 0
    
    cmpq    $0, %r10
    je      .Lscalar_tail
    
.Lvec_inner:
    # j < n_vec
    # Load A[i][j..j+3] from rax + 8*rdi
    vmovupd (%rax, %rdi, 8), %ymm4
    # Load y_1[j..j+3]
    vmovupd (%r15, %rdi, 8), %ymm5
    
    # For x1: ymm2 += A * y_1
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    
    # For x2: x2[j..j+3] += A * y_2[i]
    # Need A again, so reload
    vmovupd (%rax, %rdi, 8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd (%r14, %rdi, 8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r14, %rdi, 8)
    
    addl    $4, %edi
    cmpq    %r10, %rdi
    jl      .Lvec_inner
    
.Lscalar_tail:
    # Reduce ymm2 to scalar in xmm0
    vextractf128 $0, %ymm2, %xmm0
    vextractf128 $1, %ymm2, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    # Now xmm0 has two doubles: [sum_low, sum_high]
    vshufpd $1, %xmm0, %xmm0, %xmm1  # xmm1 = [high, high]
    vaddsd  %xmm1, %xmm0, %xmm0      # xmm0 = low + high
    
    # Scalar tail: j from n_vec to n-1
    movq    %r10, %rcx          # rcx = j (byte offset in terms of elements)
    cmpq    %r12, %r10
    je      .Lfinish_row
    
.Lscalar_tail_inner:
    # A[i][j] at rax + 8*rcx
    movsd   (%rax, %rcx, 8), %xmm4
    
    # y_1[j]
    movsd   (%r15, %rcx, 8), %xmm5
    
    # dot += A[i][j] * y_1[j]
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    
    # x2[j] += A[i][j] * y_2[i]
    movsd   (%rax, %rcx, 8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  (%r14, %rcx, 8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    movsd   %xmm5, (%r14, %rcx, 8)
    
    addq    $1, %rcx
    cmpq    %r12, %rcx
    jl      .Lscalar_tail_inner
    
.Lfinish_row:
    # x1[i] += xmm0
    vmovsd  (%r13, %rsi, 8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    movsd   %xmm1, (%r13, %rsi, 8)
    
    # Next row
    addl    $1, %esi
    cmpq    %r12, %rsi
    jl      .Lrow_loop
    
    vzeroupper
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.Lall_scalar:
    # n < 4, all scalar
    xorl    %esi, %esi
.Lall_scalar_row:
    xorps   %xmm0, %xmm0
    movsd   (%rbx, %rsi, 8), %xmm3
    
    xorl    %edi, %edi
.Lall_scalar_inner:
    # A[i][j] at r11 + 8*(i*n + j)
    movq    %rsi, %rax
    imulq   %r12, %rax
    leaq    (%r11, %rax, 8), %rax
    leaq    (%rax, %rdi, 8), %rax
    
    movsd   (%rax), %xmm4
    movsd   (%r15, %rdi, 8), %xmm5
    
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    
    movsd   (%rax), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  (%r14, %rdi, 8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    movsd   %xmm5, (%r14, %rdi, 8)
    
    addl    $1, %edi
    cmpq    %r12, %rdi
    jl      .Lall_scalar_inner
    
    vmovsd  (%r13, %rsi, 8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    movsd   %xmm1, (%r13, %rsi, 8)
    
    addl    $1, %esi
    cmpq    %r12, %rsi
    jl      .Lall_scalar_row
    
    vzeroupper
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
