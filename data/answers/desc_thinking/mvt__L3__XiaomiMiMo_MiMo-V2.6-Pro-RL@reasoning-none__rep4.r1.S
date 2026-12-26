    .text
    .globl mvt
    .type mvt, @function

# x86-64 System V ABI Arguments:
# rdi = n
# rsi = x1 (double*)
# rdx = x2 (double*)
# rcx = y_1 (double*)
# r8  = y_2 (double*)
# r9  = A   (double*)

mvt:
    pushq %rbp
    movq %rsp, %rbp
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %rbx          # rbx = n
    movq %rsi, %r12          # r12 = x1
    movq %rdx, %r13          # r13 = x2
    movq %rcx, %r14          # r14 = y_1
    movq %r8,  %r15          # r15 = y_2
    movq %r9,  %r10          # r10 = A
    
    cmpq $1, %rbx
    jl .Lmvt_done

    xorq %r9, %r9            # r9 = i
    xorq %r8, %r8            # r8 = i multiplier/offset accumulator

.Lmvt_main_loop:
    # Calculate pointers
    # r10 is A base
    leaq (%r10, %r8, 8), %r5  # r5 = &A[i][0] -> row ptr
    
    # x1 accumulation in xmm9
    vxorpd %xmm9, %xmm9, %xmm9
    
    # y2[i] broadcast
    vmovddup (%r15, %r9, 8), %ymm8 # ymm8 = y2[i] repeated 4 times

    xorq %rcx, %rcx          # rcx = j
    
.Lmvt_simd_loop:
    movq %rbx, %rax
    subq %rcx, %rax          # rax = n - j
    cmpq $4, %rax
    jl .Lmvt_tail_check

    vmovupd (%r5, %rcx, 8), %ymm0   # ymm0 = A[j:j+4]
    vmovupd (%r14, %rcx, 8), %ymm1  # ymm1 = y1[j:j+4]
    
    # --- x1 Accumulation ---
    vmulpd %ymm1, %ymm0, %ymm2      # ymm2 = A * y1
    vaddpd %ymm2, %ymm9, %ymm9      # Acc x1 += 
    
    # --- x2 Update ---
    vmovupd (%r13, %rcx, 8), %ymm3  # ymm3 = x2[j:j+4]
    vmulpd %ymm8, %ymm0, %ymm4      # ymm4 = A * y2[i]
    vaddpd %ymm4, %ymm3, %ymm3      # ymm3 += A * y2[i]
    vmovupd %ymm3, (%r13, %rcx, 8)  # Store x2
    
    addq $4, %rcx
    jmp .Lmvt_simd_loop

.Lmvt_tail_check:
    cmpq %rcx, %rbx
    je .Lmvt_vec_done

.Lmvt_scalar_loop:
    movsd (%r5, %rcx, 8), %xmm0     # A[j:j+1]
    movsd (%r14, %rcx, 8), %xmm1    # y1[j:j+1]
    
    mulsd %xmm1, %xmm0              # A * y1
    addsd %xmm0, %xmm9              # Acc x1
    
    vmovsd (%r5, %rcx, 8), %xmm2    # A[j:j+1]
    vmovsd (%r15, %r9, 8), %xmm3    # y2[i]
    mulsd %xmm3, %xmm2              # A * y2[i]
    addsd %xmm2, (%r13, %rcx, 8)    # x2 += A * y2[i]
    
    incq %rcx
    cmpq %rcx, %rbx
    jne .Lmvt_scalar_loop

.Lmvt_vec_done:
    # Reduce ymm9 to scalar
    vextractf128 $1, %ymm9, %xmm1
    vaddpd %xmm1, %xmm9, %xmm0
    vshufpd $1, %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    # or vperm2f128 + vhaddpd
    
    addsd %xmm0, (%r12, %r9, 8)     # x1[i] += sum
    
    incq %r9
    addq %rbx, %r8         # i_offset += n 
    cmpq %r9, %rbx
    jne .Lmvt_main_loop

.Lmvt_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
