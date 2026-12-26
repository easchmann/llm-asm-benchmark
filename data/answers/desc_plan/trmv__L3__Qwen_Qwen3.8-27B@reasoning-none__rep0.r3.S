.file	"trmv.S"
.text
.globl	trmv
.type	trmv, @function

trmv:
    # Arguments (System V x86-64):
    # %rdi = n
    # %rsi = L
    # %rdx = x
    # %rcx = y
    
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    
    # Initialize
    xorq    %rax, %rax              # i = 0
    movq    %rsi, %r12              # %r12 = current row base pointer (L[i*n])
    movq    %rdi, %r10
    shlq    $3, %r10                # %r10 = n * 8 (row stride in bytes)

.outer_loop:
    # Check if i < n
    cmpq    %rdi, %rax
    jae     .done
    
    # Setup inner loop variables
    leaq    1(%rax), %r8            # count = i + 1
    movq    %rdx, %r9               # %r9 = pointer to x[j], starts at x[0]
    movq    %r12, %r13              # %r13 = pointer to L[i][j], starts at L[i][0]
    
    # Zero accumulator
    vpxor   %ymm15, %ymm15, %ymm15  # ymm15 = 0
    
    # Vectorized inner loop (process 4 doubles at a time using 1 YMM register)
    cmpq    $4, %r8
    jb      .inner_scalar_start

.inner_vector:
    # Load 4 doubles from L
    vmovupd (%r13), %ymm0
    
    # Load 4 doubles from x
    vmovupd (%r9), %ymm1
    
    # Fused multiply-add: ymm15 += ymm0 * ymm1
    # vfmadd213pd dst, src1, src2 -> dst = src1 * src2 + dst
    # Here: ymm15 = ymm0 * ymm1 + ymm15
    vfmadd213pd %ymm1, %ymm0, %ymm15
    
    # Advance pointers
    addq    $32, %r13
    addq    $32, %r9
    subq    $4, %r8                 # 4 elements processed
    
    cmpq    $4, %r8
    jge     .inner_vector

.inner_scalar_start:
    # Scalar remainder loop
    # %r8 contains the number of elements left (0-3)
    
.tail_loop:
    cmpq    $0, %r8
    je      .tail_done
    
    # Process one double
    movsd   (%r13), %xmm0
    mulsd   (%r9), %xmm0
    vaddsd  %xmm0, %xmm15, %xmm15   # Add to lane 0 of ymm15
    
    addq    $8, %r13
    addq    $8, %r9
    subq    $1, %r8
    jmp     .tail_loop

.tail_done:
    # Horizontal sum of ymm15
    # ymm15 contains [s0, s1, s2, s3]
    # Sum = s0 + s1 + s2 + s3
    
    # Step 1: Add high 128 bits to low 128 bits
    # vextractf128 xmm1, ymm0, imm8 -> xmm1 = high 128 bits of ymm0
    vextractf128 %ymm15, %xmm0, 1   # xmm0 = [s3, s2] (high 128 bits)
    # vaddpd xmm1, xmm0, imm8 or xmm1, xmm0 -> xmm1 = xmm1 + xmm0
    # Here: xmm15 = low 128 bits of ymm15 = [s0, s1]
    # We want xmm15 = xmm15 + xmm0
    vaddpd %xmm0, %xmm15, %xmm15   # xmm15 = [s0+s2, s1+s3]
    
    # Step 2: Extract upper 64 bits from xmm15 and add to lower 64 bits
    # vextractf64x2 xmm1, xmm0, imm8 -> xmm1 = element imm8 of xmm0
    vextractf64x2 %xmm15, %xmm0, 1  # xmm0 = s1+s3 (upper 64 bits)
    # vaddsd xmm1, xmm0 -> xmm1 = xmm1[0] + xmm0[0]
    vaddsd %xmm0, %xmm15, %xmm15   # xmm15[0] = s0+s2 + s1+s3 = s0+s1+s2+s3
    
    # Store to y[i]
    movsd   %xmm15, (%rcx, %rax, 8)
    
    # Next iteration
    addq    $1, %rax
    addq    %r10, %r12              # Move row base to next row
    
    jmp     .outer_loop

.done:
    # Restore callee-saved registers
    popq    %r12
    popq    %rbx
    ret

.size trmv, .-trmv
