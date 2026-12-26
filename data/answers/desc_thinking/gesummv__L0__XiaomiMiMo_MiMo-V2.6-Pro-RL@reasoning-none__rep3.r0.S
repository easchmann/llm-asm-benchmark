.globl gesummv

# System V Argument Passing:
# rdi: n      (long)
# xmm0: alpha (double)
# xmm1: beta  (double)
# rsi: A     (const double *)
# rdx: B     (const double *)
# rcx: tmp   (double *)
# r8:  x     (const double *)
# r9:  y     (double *)

# Registers used in inner loop (AVX2 path):
# r10: i (outer index)
# r11: j (inner index)
# rbx: &A[i*n]
# rbp: &B[i*n]
# r12: base address of x
# r13: &tmp[i]

.text
gesummv:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Check for n <= 0
    testq %rdi, %rdi
    jle .Lend
    
    # Save arguments that might be clobbered by callee-saved setup
    # rsi(A), rdx(B), rcx(tmp), r8(x), r9(y) are preserved until used
    # xmm0(alpha), xmm1(beta) are preserved
    
    # Setup pointers
    movq %rsi, %rbx      # rbx used as current row pointer for A
    movq %rdx, %rbp      # rbp used as current row pointer for B
    movq %r8,  %r12      # r12 = x base
    movq %rcx, %r14      # r14 = tmp base
    movq %r9,  %r15      # r15 = y base
    
    xorq %r10, %r10      # i = 0
    
.Louter_loop:
    # Check SIMD availability
    xorl %eax, %eax
    cpuid
    movl $7, %eax
    xorl %ecx, %ecx
    cpuid
    # Check AVX2 bit in EBX (bit 5)
    testl $32, %ebx
    jnz .Lsimd_or_scalar

.Lscalar_fallback:
    # --- Scalar Implementation ---
    xorpd %xmm4, %xmm4   # acc_tmp = 0.0
    xorpd %xmm5, %xmm5   # acc_y = 0.0
    
    xorq %r11, %r11      # j = 0

.Lscalar_inner:
    movsd (%r12, %r11, 8), %xmm2 # x[j]
    
    # tmp
    movsd (%rbx, %r11, 8), %xmm3 # A[..]
    mulsd %xmm2, %xmm3
    addsd %xmm4, %xmm3
    movapd %xmm3, %xmm4
    
    # y
    movsd (%rbp, %r11, 8), %xmm3 # B[..]
    mulsd %xmm2, %xmm3
    addsd %xmm5, %xmm3
    movapd %xmm3, %xmm5
    
    incq %r11
    cmpq %rdi, %r11
    jl .Lscalar_inner

    # Combine
    mulsd %xmm0, %xmm4   # alpha * tmp
    mulsd %xmm1, %xmm5   # beta * y
    addsd %xmm5, %xmm4
    
    movsd %xmm4, (%r15, %r10, 8) # y[i]
    
    # Update pointers
    addq %rdi, %rbx
    addq %rdi, %rbp
    
    incq %r10
    cmpq %rdi, %r10
    jl .Louter_loop
    jmp .Lend

.Lsimd_or_scalar:
    # Check if n >= 4 for vectorization
    cmpq $4, %rdi
    jl .Lscalar_fallback

    broadcastsd %xmm0, %ymm6
    broadcastsd %xmm1, %ymm7
    
    movq %r10, %rax      # i (shadow)
    
.Lsimd_outer_loop:
    xorpd %xmm4, %xmm4   # acc_tmp scalar
    xorpd %xmm5, %xmm5   # acc_y scalar
    
    # Vector Accumulators
    vxorpd %ymm0, %ymm0, %ymm0 # v_acc_tmp
    vxorpd %ymm1, %ymm1, %ymm1 # v_acc_y
    
    xorq %r11, %r11      # j = 0

.Lsimd_nomem_mask_loop:
    movq %rdi, %r13
    subq %r11, %r13
    cmpq $4, %r13
    jl .Lsimd_scalar_tail
    
    vmovupd (%r12, %r11, 8), %ymm2 # x[j] (4 doubles)
    
    # tmp
    vmovupd (%rbx, %r11, 8), %ymm3 # A[..]
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    
    # y
    vmovupd (%rbp, %r11, 8), %ymm3 # B[..]
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1
    
    addq $4, %r11
    
    # Check next iteration size
    movq %rdi, %r13
    subq %r11, %r13
    cmpq $4, %r13
    jge .Lsimd_nomem_mask_loop
    
    # If tail is 0, skip scalar tail
    testq %r13, %r13
    jle .Lsimd_merge
    
.Lsimd_scalar_tail:
    movsd (%r12, %r11, 8), %xmm2
    
    movsd (%rbx, %r11, 8), %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm4, %xmm3
    movapd %xmm3, %xmm4
    
    movsd (%rbp, %r11, 8), %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm5, %xmm3
    movapd %xmm3, %xmm5
    
    incq %r11
    cmpq %rdi, %r11
    jl .Lsimd_scalar_tail

.Lsimd_merge:
    # Horizontal add YMM0 and YMM1
    # v1 = ymm0 ; tmp1 = ymm0
    
    vextractf128 $1, %ymm0, %xmm3
    vaddpd %xmm3, %xmm0, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    addsd %xmm3, %xmm4
    
    vextractf128 $1, %ymm1, %xmm3
    vaddpd %xmm3, %ymm1, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    addsd %xmm3, %xmm5
    
    # Combine
    mulsd %xmm6, %xmm4   # alpha * tmp
    mulsd %xmm7, %xmm5   # beta * y
    addsd %xmm5, %xmm4
    
    movsd %xmm4, (%r15, %rax, 8) # y[i]
    
    # Update row pointers
    addq %rdi, %rbx
    addq %rdi, %rbp
    
    incq %rax
    cmpq %rdi, %rax
    jl .Lsimd_outer_loop

.Lend:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .note.GNU-stack,"",@progbits
