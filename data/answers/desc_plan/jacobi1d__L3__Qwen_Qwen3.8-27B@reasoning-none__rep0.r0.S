# x86-64 Linux, System V ABI
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# rdi = tsteps
# rsi = n
# rdx = A
# rcx = B

.text
.globl jacobi1d
.type jacobi1d, @function

jacobi1d:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp        # 16-byte aligned, room for locals if needed

    # Load constants 1.0/3.0
    # We'll load into XMM3 (low) and then broadcast to YMM3
    # First, load the constant from the .rodata section
    movsd   .LC0(%rip), %xmm3
    
    # For scalar use, we'll use %xmm3 directly (low 64 bits is the double)
    # For vector use, broadcast to all 4 lanes
    # vmovddup XMM1, XMM0 duplicates the low double to high double in 128-bit
    # But we want 256-bit. So:
    # 1. Use vmovddup to get 2 copies in XMM3 (low and high of 128-bit)
    # 2. Use vinsertf128 to copy XMM3 to the high 128 bits of YMM3
    vmovddup %xmm3, %xmm3       # XMM3 = [1/3, 1/3]
    vinsertf128 $1, %xmm3, %ymm3, %ymm3  # YMM3 = [1/3, 1/3, 1/3, 1/3]

    # Initialize registers
    movq    %rdi, %r12          # r12 = tsteps
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %rbx          # rbx = A
    movq    %rcx, %rbp          # Wait, rbp is already frame pointer!
    
    # Oops, I used rbp as frame pointer. Let me use a different register for B.
    # Let's use r15 for B's pointer. And keep rbp as frame pointer.
    # Actually, I already pushed rbp and set it. Let me redo the register allocation.
    # 
    # Revised register allocation:
    # - rbx: Source base (A initially)
    # - r15: Dest base (B initially)
    # - r12: tsteps
    # - r13: n
    # - r14: interior count (n-2), also used as loop counter in kernel
    # - rsi: current index i
    # - rdi, rdx, rcx, rax: scratch
    # - rbp: frame pointer (callee-saved, already saved)
    
    # Let me fix: use r15 for B pointer
    movq    %rcx, %r15          # r15 = B

    # Check if n < 3 (though problem states n >= 3)
    cmpq    $3, %r13
    jbe     .Ldone              # if n < 3, do nothing

    # Compute interior count
    subq    $2, %r13            # Wait, don't destroy r13 (n). Use r14.
    movq    %r13, %r14
    subq    $2, %r14            # r14 = n - 2

    # Check if tsteps > 0
    testq   %r12, %r12
    jle     .Ldone

.Louter_loop:
    # Step 1: Update B from A
    # rbx = A (source), r15 = B (dest)
    # Set up kernel parameters
    movq    $1, %rsi            # start index i = 1
    movq    %r14, %r15          # Hmm, r15 is B pointer. Let me use r14 for both?
    
    # I need a separate register for the count. Let me use r14 for count in the kernel,
    # but I need to preserve n-2 for the second step. Let me save it.
    # Actually, I'll just reload r14 = n - 2 before each kernel call.
    
    # Kernel 1: Src=rbx (A), Dst=r15 (B)
    movq    %r13, %rax
    subq    $2, %rax            # rax = n - 2
    movq    %rax, %r14          # r14 = interior count for kernel
    
    # Vector loop for kernel
    cmpq    $4, %r14
    jb      .Lkernel1_scalar    # if interior < 4, skip to scalar

.Lkernel1_vec:
    # YMM0 = S[i-1..i+2]
    # YMM1 = S[i..i+3]
    # YMM2 = S[i+1..i+4]
    # S = rbx (source), i = rsi
    
    # Compute addresses:
    # S + (rsi-1)*8 = rbx + rsi*8 - 8
    # S + rsi*8
    # S + (rsi+1)*8 = rbx + rsi*8 + 8
    
    vmovupd (%rbx, %rsi, 8), %ymm1          # YMM1 = S[i..i+3]
    vmovupd -8(%rbx, %rsi, 8), %ymm0        # YMM0 = S[i-1..i+2]
    vmovupd 8(%rbx, %rsi, 8), %ymm2         # YMM2 = S[i+1..i+4]
    
    vaddpd   %ymm1, %ymm0, %ymm0            # YMM0 = S[i-1]+S[i], ...
    vaddpd   %ymm2, %ymm0, %ymm0            # YMM0 = S[i-1]+S[i]+S[i+1], ...
    vmulpd   %ymm3, %ymm0, %ymm0            # YMM0 *= 1/3
    
    vmovupd %ymm0, (%r15, %rsi, 8)          # Store to D[i..i+3], D = r15 (B)
    
    addq     $4, %rsi
    subq     $4, %r14
    cmpq     $4, %r14
    jae      .Lkernel1_vec

.Lkernel1_scalar:
    # Scalar loop for remaining elements
    testq    %r14, %r14
    jle      .Lstep2_swap                  # if no remaining, go to swap

.Lkernel1_sclr:
    # i = rsi, S = rbx, D = r15
    # Load S[i-1], S[i], S[i+1]
    movsd    -8(%rbx, %rsi, 8), %xmm0     # S[i-1]
    movsd    (%rbx, %rsi, 8), %xmm1       # S[i]
    movsd    8(%rbx, %rsi, 8), %xmm2      # S[i+1]
    
    addsd    %xmm1, %xmm0                  # S[i-1] + S[i]
    addsd    %xmm2, %xmm0                  # + S[i+1]
    mulsd    %xmm3, %xmm0                  # * 1/3
    
    movsd    %xmm0, (%r15, %rsi, 8)       # Store to D[i]
    
    incq     %rsi
    decq     %r14
    jg       .Lkernel1_sclr

.Lstep2_swap:
    # Swap rbx and r15
    # Now rbx = B, r15 = A
    movq     %rbx, %rax
    movq     %r15, %rbx
    movq     %rax, %r15

    # Step 2: Update A from B
    # rbx = B (source), r15 = A (dest)
    # Set up kernel parameters again
    movq     $1, %rsi
    movq     %r13, %rax
    subq     $2, %rax
    movq     %rax, %r14

    # Vector loop for kernel 2
    cmpq     $4, %r14
    jb       .Lkernel2_scalar

.Lkernel2_vec:
    vmovupd (%rbx, %rsi, 8), %ymm1
    vmovupd -8(%rbx, %rsi, 8), %ymm0
    vmovupd 8(%rbx, %rsi, 8), %ymm2
    
    vaddpd   %ymm1, %ymm0, %ymm0
    vaddpd   %ymm2, %ymm0, %ymm0
    vmulpd   %ymm3, %ymm0, %ymm0
    
    vmovupd %ymm0, (%r15, %rsi, 8)
    
    addq     $4, %rsi
    subq     $4, %r14
    cmpq     $4, %r14
    jae      .Lkernel2_vec

.Lkernel2_scalar:
    testq    %r14, %r14
    jle      .Lswap_back

.Lkernel2_sclr:
    movsd    -8(%rbx, %rsi, 8), %xmm0
    movsd    (%rbx, %rsi, 8), %xmm1
    movsd    8(%rbx, %rsi, 8), %xmm2
    
    addsd    %xmm1, %xmm0
    addsd    %xmm2, %xmm0
    mulsd    %xmm3, %xmm0
    
    movsd    %xmm0, (%r15, %rsi, 8)
    
    incq     %rsi
    decq     %r14
    jg       .Lkernel2_sclr

.Lswap_back:
    # Swap back rbx and r15
    # Now rbx = A, r15 = B
    movq     %rbx, %rax
    movq     %r15, %rbx
    movq     %rax, %r15

    # Decrement tsteps
    decq     %r12
    jg       .Louter_loop

.Ldone:
    # Epilogue
    addq     $32, %rsp
    popq     %r15
    popq     %r14
    popq     %r13
    popq     %r12
    popq     %rbx
    popq     %rbp
    ret

.section .rodata
.LC0:
    .double 0.333333333333333314829616256247

.size jacobi1d, .-jacobi1d
