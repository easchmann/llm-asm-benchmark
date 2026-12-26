    .text
    .globl gesummv
    .type gesummv, @function
    .intel_syntax noprefix

gesummv:
    push   rbp
    push   rbx
    push   r12
    push   r13
    push   r14
    push   r15
    mov    rbp, rsp
    sub    rsp, 32

    # Save x and y from stack
    # At entry:
    # rdi = n, rsi = alpha, rdx = beta, rcx = A, r8 = B, r9 = tmp
    # Stack: x at [rbp+8], y at [rbp+16] (after push rbp, rsp points to saved rbp, so original rsp is rbp+8)
    # Wait, let's trace carefully.
    # Entry:
    # [rsp+0] = return addr? No, x86-64 call pushes return addr.
    # But the problem says "x (offset +8 from rsp at entry)" and "y (offset +16 from rsp at entry)".
    # This implies the caller has already set up the stack such that:
    # [rsp+0] = something (maybe return addr or padding)
    # [rsp+8] = x
    # [rsp+16] = y
    # However, standard SysV ABI:
    # Arguments 1-6: rdi, rsi, rdx, rcx, r8, r9
    # Argument 7 and beyond: stack.
    # The function signature is:
    # void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
    # 1: n (rdi)
    # 2: alpha (rsi)
    # 3: beta (rdx)
    # 4: A (rcx)
    # 5: B (r8)
    # 6: tmp (r9)
    # 7: x (stack)
    # 8: y (stack)
    
    # When we enter the function, [rsp] holds the return address.
    # [rsp+8] holds x.
    # [rsp+16] holds y.
    
    # We push rbp. Now [rsp] = old rbp. [rsp+8] = return addr. [rsp+16] = x. [rsp+24] = y.
    # Then we do mov rbp, rsp. So rbp = rsp.
    # [rbp] = old rbp
    # [rbp+8] = return addr
    # [rbp+16] = x
    # [rbp+24] = y
    
    mov    r10, qword ptr [rbp+16]  # x
    mov    r11, qword ptr [rbp+24]  # y
    
    mov    r12, rdi                  # n
    mov    r13, rcx                  # A
    mov    r14, r8                   # B
    mov    r15, r9                   # tmp
    
    # Save alpha and beta to local variables on stack
    # [rbp-8] = alpha pointer? No, alpha is a double passed in rsi.
    # The argument is `double alpha`, which is passed in xmm0? 
    # Wait, System V AMD64 ABI:
    # "Floating point values are passed in XMM registers".
    # So `double alpha` is in `xmm0`?
    # Let's check the argument order for floating point.
    # "The first eight floating-point arguments are passed in XMM0 through XMM7."
    # So:
    # alpha -> xmm0
    # beta -> xmm1
    # 
    # But wait, the prompt says:
    # `long n` (integer, rdi)
    # `double alpha` (float, xmm0)
    # `double beta` (float, xmm1)
    # `const double *A` (pointer, rdx) -- Wait, integer/pointer arguments:
    # 
    # Let's re-read the SysV ABI rules carefully.
    # "The first eight integer or pointer arguments are passed in RDI, RSI, RDX, RCX, R8, R9, R10, R11."
    # "The first eight floating-point arguments are passed in XMM0 through XMM7."
    # 
    # Arguments:
    # 1. n (integer) -> rdi
    # 2. alpha (float) -> xmm0
    # 3. beta (float) -> xmm1
    # 4. A (pointer) -> rsi
    # 5. B (pointer) -> rdx
    # 6. tmp (pointer) -> rcx
    # 7. x (pointer) -> r8
    # 8. y (pointer) -> r9
    # 
    # Wait, pointers are considered "integer" class for register allocation in SysV?
    # Yes, "General purpose registers are used for arguments that are not floating-point."
    # So pointers use integer registers.
    # 
    # So:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8 = x
    # r9 = y
    # 
    # This changes everything! My previous assumption about rsi holding alpha (as a pointer? or value?) was wrong if it's a double.
    # If alpha is a double, it's in xmm0.
    # 
    # Let's verify the plan's assumption. The plan said:
    # "rsi: alpha (scalar double)"
    # But if it's a double, it's in xmm0.
    # 
    # I need to capture alpha and beta from xmm0 and xmm1.
    
    # Save alpha and beta to stack so we can reload them or keep them.
    # I will store the doubles to stack local variables.
    movq   qword ptr [rbp-8], xmm0   # Save alpha
    movq   qword ptr [rbp-16], xmm1  # Save beta
    
    # Now, update pointer assignments based on correct ABI:
    # rdi = n
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8 = x
    # r9 = y
    
    mov    r10, r8                   # x
    mov    r11, r9                   # y
    mov    r12, rdi                  # n
    mov    r13, rsi                  # A
    mov    r14, rdx                  # B
    mov    r15, rcx                  # tmp

    # Calculate row stride: n * 8
    mov    r8, r12
    shl    r8, 3                     # r8 = n * 8

    # --- Pass 1: tmp[i] = alpha * (A[i] . x) ---
    mov    rbx, r12                  # outer loop count
    mov    r9, r13                   # A row pointer (using r9 as temp, will restore r9 later? No, r9 is volatile, but we saved y in r11. We can use r9 for A row)

.pass1_outer:
    mov    rcx, r10                  # x pointer
    mov    rdx, r9                   # A row current pointer
    
    # Zero accumulators
    # Use xorpd to zero out
    xorpd  xmm1, xmm1                # scalar accumulator for tail (xmm1)
    # Wait, xmm1 was used to save beta. We overwrote it?
    # No, we saved beta to memory [rbp-16]. So xmm1 is free to use as a temp?
    # Yes, xmm0-xmm7 are caller-saved (except xmm6/7 which are callee-saved? No, xmm0-5 are caller saved, xmm6-7 are callee saved in SysV? 
    # Actually, xmm0-7 are caller saved. Wait.
    # SysV: xmm0-7 are caller saved. 
    # So we can clobber them freely.
    
    # Let's use xmm1 as scalar tail accumulator.
    # Let's use ymm0 as vector accumulator.
    xorpd  ymm0, ymm0                # vector accumulator (zeros ymm0)

    # Vector part of dot product
    # Count = n & ~3
    mov    r13, r12                  # temp count (r13 was A, but we don't need A base anymore, r9 has current row)
    and    r13, -4                   # count multiple of 4
    jz     .pass1_tail_start

.pass1_vec:
    vmovupd ymm2, ymmword ptr [rcx]  # Load 4 doubles from x
    vmovupd ymm3, ymmword ptr [rdx]  # Load 4 doubles from A row
    vmulpd  ymm2, ymm2, ymm3
    vaddpd  ymm0, ymm0, ymm2
    
    add     rcx, 32
    add     rdx, 32
    sub     r13, 4
    jnz     .pass1_vec

.pass1_tail_start:
    # Tail part
    mov     r13, r12
    and     r13, 3                   # remainder
    jz      .pass1_reduce

.pass1_tail:
    movsd   xmm2, qword ptr [rcx]
    movsd   xmm3, qword ptr [rdx]
    mulsd   xmm2, xmm2, xmm3
    addsd   xmm1, xmm1, xmm2
    
    add     rcx, 8
    add     rdx, 8
    sub     r13, 1
    jnz     .pass1_tail

.pass1_reduce:
    # Horizontal sum of ymm0
    # ymm0 has 4 partial sums.
    # Extract high 128 bits
    vextractf128 xmm4, ymm0, 1
    # Add low and high
    vaddpd     xmm4, xmm4, xmm0     # xmm4 = [s0+s2, s1+s3]
    # Horizontal add
    # Use movhpd to get high double?
    # Or just shufpd?
    # shufpd xmm5, xmm4, xmm4, 1   # [s1+s3, s1+s3]
    # addsd xmm4, xmm4, xmm5
    
    # Simpler:
    # movsd xmm5, xmm4        # low
    # movhpd xmm5, [rsp+?]   # can't do easily
    # 
    # Use unpackhpd?
    # Or just:
    # shufpd xmm5, xmm4, xmm4, 1
    # addsd xmm4, xmm4, xmm5
    shufpd   xmm5, xmm4, xmm4, 1   # xmm5 = [high, high]
    addsd    xmm4, xmm4, xmm5      # xmm4 = [sum, sum]
    
    # Add tail scalar sum
    addsd    xmm4, xmm4, xmm1      # xmm4 = total dot product
    
    # Scale by alpha
    # Load alpha from stack
    movsd    xmm6, qword ptr [rbp-8]
    mulsd    xmm4, xmm4, xmm6
    
    # Store to tmp
    movsd    qword ptr [r15], xmm4
    
    # Advance pointers
    add      r9, r8                # A += stride
    add      r15, 8                # tmp += 8
    sub      rbx, 1
    jnz      .pass1_outer

    # --- Pass 2: y[i] = tmp[i] + beta * (B[i] . x) ---
    # Reset tmp pointer to base
    sub      r15, r8               # r15 = tmp base

    mov      rbx, r12              # outer loop count
    mov      r9, r14               # B row pointer

.pass2_outer:
    mov    rcx, r10                # x pointer
    mov    rdx, r9                 # B row current pointer
    
    xorpd  xmm1, xmm1              # scalar accumulator
    xorpd  ymm0, ymm0              # vector accumulator

    # Vector part
    mov    r13, r12
    and    r13, -4
    jz     .pass2_tail_start

.pass2_vec:
    vmovupd ymm2, ymmword ptr [rcx]
    vmovupd ymm3, ymmword ptr [rdx]
    vmulpd  ymm2, ymm2, ymm3
    vaddpd  ymm0, ymm0, ymm2
    
    add     rcx, 32
    add     rdx, 32
    sub     r13, 4
    jnz     .pass2_vec

.pass2_tail_start:
    mov     r13, r12
    and     r13, 3
    jz      .pass2_reduce

.pass2_tail:
    movsd   xmm2, qword ptr [rcx]
    movsd   xmm3, qword ptr [rdx]
    mulsd   xmm2, xmm2, xmm3
    addsd   xmm1, xmm1, xmm2
    
    add     rcx, 8
    add     rdx, 8
    sub     r13, 1
    jnz     .pass2_tail

.pass2_reduce:
    vextractf128 xmm4, ymm0, 1
    vaddpd     xmm4, xmm4, xmm0
    shufpd     xmm5, xmm4, xmm4, 1
    addsd      xmm4, xmm4, xmm5
    addsd      xmm4, xmm4, xmm1     # total dot product
    
    # Scale by beta
    movsd    xmm6, qword ptr [rbp-16]
    mulsd    xmm4, xmm4, xmm6
    
    # Load tmp[i]
    movsd    xmm5, qword ptr [r15]
    
    # Add
    addsd    xmm4, xmm4, xmm5
    
    # Store to y
    movsd    qword ptr [r11], xmm4
    
    # Advance pointers
    add      r9, r8                # B += stride
    add      r15, 8                # tmp += 8
    add      r11, 8                # y += 8
    sub      rbx, 1
    jnz      .pass2_outer

    # Epilogue
    vzeroupper
    leave
    ret

    .size gesummv, .-gesummv
