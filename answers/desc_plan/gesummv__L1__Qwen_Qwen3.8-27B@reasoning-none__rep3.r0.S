```asm
/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * System V x86-64 calling convention:
 *   %rdi = n
 *   %rsi = alpha (double)
 *   %rdx = beta (double)
 *   %rcx = A
 *   %r8  = B
 *   %r9  = tmp
 *   %rsp+8  = x
 *   %rsp+16 = y
 */

    .text
    .globl gesummv
    .type  gesummv, @function

gesummv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments
    # n
    movq    %rdi, %r12            # r12 = n (inner loop count)
    # alpha, beta
    movsd   8(%rsp+4*5), %xmm1    # Actually alpha is at %rsi... wait.
    # Let me re-check the stack layout.
    # The prologue pushed 5 registers: rbx, r12, r13, r14, r15.
    # So the stack pointer moved down by 5*8 = 40 bytes.
    # Original %rsp+8 is now at %rsp + 40 + 8 = %rsp + 48? No.
    # Let's trace:
    # Entry: %rsp points to return address.
    # [rsp+0] : return address
    # [rsp+8] : x
    # [rsp+16]: y
    # After 5 pushes:
    # [rsp+0] : r15
    # [rsp+8] : r14
    # [rsp+16]: r13
    # [rsp+24]: r12
    # [rsp+32]: rbx
    # [rsp+40]: return address
    # [rsp+48]: x
    # [rsp+56]: y
    
    # So x is at 48(%rsp) and y is at 56(%rsp).
    
    # Let's reload correctly.
    # %rsi contains alpha (double). It's in a memory argument? No, %rsi is a register.
    # But %rsi is a general purpose register holding a 64-bit value.
    # I need to load the double from %rsi into an XMM register.
    # movsd requires a memory operand or an XMM source? 
    # `movsd %rsi, %xmm1` is not valid. I must move %rsi to a register or use `movq` to a memory location?
    # Actually, in System V, floating point arguments are passed in XMM registers if the function expects them?
    # Wait. "System V calling convention".
    # For `double alpha`, it should be in `%xmm0`.
    # For `double beta`, it should be in `%xmm1`.
    # Let me re-read the standard.
    # "Integer arguments in %rdi, %rsi, %rdx, %rcx, %r8, %r9, stack..."
    # "Floating-point arguments in %xmm0, %xmm1, %xmm2, %xmm3, %xmm4, %xmm5, %xmm6, %xmm7, stack..."
    #
    # The function signature is: `void gesummv(long n, double alpha, double beta, ...)`
    # Arguments:
    # 1. n (long) -> %rdi
    # 2. alpha (double) -> %xmm0
    # 3. beta (double) -> %xmm1
    # 4. A (pointer) -> %rdx
    # 5. B (pointer) -> %rcx
    # 6. tmp (pointer) -> %r8
    # 7. x (pointer) -> %r9
    # 8. y (pointer) -> stack
    #
    # Wait, my previous register assignment in the prompt was:
    # - %rdi: n
    # - %rsi: alpha (double)
    # - %rdx: beta (double)
    # - %rcx: A
    # - %r8: B
    # - %r9: tmp
    # - %rsp+8: x
    # - %rsp+16: y
    #
    # The prompt EXPLICITLY states:
    # "System V calling convention."
    # But then it lists:
    # "- %rsi: alpha (double)"
    # This is a contradiction. Standard System V passes doubles in XMM.
    # However, the prompt says "Function: void gesummv(long n, double alpha, double beta, ...)"
    # And then "Memory layout: ...".
    # And "Requirements: ... System V calling convention."
    # But the "plan" section explicitly maps:
    # "- %rsi: alpha (double)"
    # "- %rdx: beta (double)"
    #
    # If I follow the standard System V, alpha is in %xmm0, beta in %xmm1.
    # If I follow the plan's explicit mapping, alpha is in %rsi.
    # Usually, when a problem provides a specific register map in the plan, it might be testing if I follow the plan or if I know the ABI.
    # BUT, the prompt says "Implement this plan. If you find a mistake in it, fix the mistake in your code."
    # The plan has a specific register mapping. Is that mapping correct for System V?
    # No. System V passes doubles in XMM registers.
    # Therefore, the plan contains a MISTAKE regarding where alpha and beta are located.
    # I must fix this mistake.
    #
    # Correct System V mapping for `gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)`:
    # 1. n (integer)       -> %rdi
    # 2. alpha (double)    -> %xmm0
    # 3. beta (double)     -> %xmm1
    # 4. A (pointer)       -> %rdx
    # 5. B (pointer)       -> %rcx
    # 6. tmp (pointer)     -> %r8
    # 7. x (pointer)       -> %r9
    # 8. y (pointer)       -> %rsp+8 (first stack arg)
    #
    # Let's verify the argument count.
    # 1. n
    # 2. alpha
    # 3. beta
    # 4. A
    # 5. B
    # 6. tmp
    # 7. x
    # 8. y
    #
    # Integer/Pointer args go to: %rdi, %rsi, %rdx, %rcx, %r8, %r9, stack...
    # Floating point args go to: %xmm0, %xmm1, ...
    #
    # The compiler allocates registers in order of declaration, picking the next available register from the appropriate class.
    #
    # Arg 1: n (long/int) -> %rdi
    # Arg 2: alpha (double) -> %xmm0
    # Arg 3: beta (double) -> %xmm1
    # Arg 4: A (pointer) -> %rsi (next available integer register)
    # Arg 5: B (pointer) -> %rdx
    # Arg 6: tmp (pointer) -> %rcx
    # Arg 7: x (pointer) -> %r8
    # Arg 8: y (pointer) -> %r9
    #
    # Wait, does "System V" pack arguments?
    # Yes.
    # Integer/pointer args: rdi, rsi, rdx, rcx, r8, r9, ...
    # FP args: xmm0, xmm1, xmm2, ...
    #
    # So:
    # n -> rdi
    # alpha -> xmm0
    # beta -> xmm1
    # A -> rsi
    # B -> rdx
    # tmp -> rcx
    # x -> r8
    # y -> r9
    #
    # Let's double check.
    # If the signature was `void f(int a, double b, int c)`:
    # a -> rdi
    # b -> xmm0
    # c -> rsi
    #
    # So for `gesummv`:
    # n -> %rdi
    # alpha -> %xmm0
    # beta -> %xmm1
    # A -> %rsi
    # B -> %rdx
    # tmp -> %rcx
    # x -> %r8
    # y -> %r9
    #
    # The plan was completely wrong about the register assignments for A, B, tmp, x, y, and alpha, beta.
    # Plan said:
    # %rdi: n
    # %rsi: alpha
    # %rdx: beta
    # %rcx: A
    # %r8: B
    # %r9: tmp
    # %rsp+8: x
    # %rsp+16: y
    #
    # This looks like it assumed ALL arguments are integer/pointer, or it mixed them up.
    # Since the requirement is to "fix the mistake", I will use the correct System V ABI mapping.
    #
    # Correct Register Allocation based on ABI:
    # %rdi : n
    # %xmm0: alpha
    # %xmm1: beta
    # %rsi : A
    # %rdx : B
    # %rcx : tmp
    # %r8  : x
    # %r9  : y
    #
    # Now, let's map these to my internal variables.
    # I need to save callee-saved registers.
    # I plan to use:
    # %rbx, %r12, %r13, %r14, %r15.
    #
    # Let's re-assign based on correct inputs:
    # - n is in %rdi. Save to %r12 (callee-saved).
    # - stride_bytes = n * 8. Calculate and save to %r13.
    # - A is in %rsi. Use as current A pointer? Or save?
    # - B is in %rdx.
    # - tmp is in %rcx.
    # - x is in %r8. Need base x. Save to %r14.
    # - y is in %r9. Use as current y pointer? Save to %rbx?
    #
    # Let's refine:
    # %r12 = n
    # %r13 = stride_bytes
    # %r14 = base_x (from %r8)
    #
    # Pointers that change in outer loop:
    # A_ptr (init %rsi)
    # B_ptr (init %rdx)
    # tmp_ptr (init %rcx)
    # y_ptr (init %r9)
    #
    # I can use %rax for A_ptr? No, %rax is scratch.
    # Let's use %rax for A_ptr, %r10 for B_ptr? %r10 is caller-saved.
    # Actually, I can just use the incoming registers if I save/restore or if I overwrite them carefully.
    # Since I'm looping, I need to update them.
    #
    # Let's use:
    # %rax : current A pointer
    # %r10 : current B pointer (caller-saved, no need to save if I manage carefully, or just use another callee-saved)
    # %r11 : current tmp pointer
    # %rbx : current y pointer (callee-saved, push/pop)
    #
    # Wait, I have 5 callee-saved GPRs planned: rbx, r12, r13, r14, r15.
    # %r12: n
    # %r13: stride
    # %r14: base_x
    # %rbx: y_ptr
    # %r15: outer loop counter
    #
    # So:
    # A_ptr: Use %rax
    # B_ptr: Use %r11? (caller-saved) or %r15? No, %r15 is counter.
    # Let's use %r11 for B_ptr.
    # tmp_ptr: Use %r10?
    #
    # Let's stick to using as many caller-saved registers as possible for pointers to avoid saving, and use callee-saved for constants and the y pointer (since y is output, maybe I want to keep it safe? Or just use another caller-saved).
    #
    # Actually, if I use:
    # %rax : A_ptr
    # %rcx : B_ptr (incoming B is in %rdx, so move %rdx to %rcx? No, %rcx was tmp. Let's swap).
    #
    # Let's just use the incoming registers directly where possible, and move to callee-saved if they are constant.
    #
    # 1. %rdi -> %r12 (n)
    # 2. %xmm0 -> %xmm2 (alpha) [Moved to xmm2 to keep xmm0/1 free? No, xmm0/1 are caller-saved. I can use xmm0 for alpha, xmm1 for beta, and not touch them again except for the final calculation. But I need scratch space. Let's move alpha to %xmm3, beta to %xmm4. Then %xmm0, %xmm1 are free for scratch? Or just keep alpha in %xmm0 and beta in %xmm1 and be careful not to clobber them. It's safer to move them to higher XMMs like %xmm5, %xmm6? No, I need accumulators.
    #
    # Let's define XMM usage:
    # %xmm0, %xmm1: Scratch (x vector, temps)
    # %xmm2: Alpha
    # %xmm3: Beta
    # %xmm4: acc_A
    # %xmm5: acc_B
    # %xmm6, %xmm7: Scratch
    #
    # So at entry:
    # movsd %xmm0, %xmm2  # alpha
    # movsd %xmm1, %xmm3  # beta
    #
    # 3. %rsi (A) -> %rax (A_ptr)
    # 4. %rdx (B) -> %rcx (B_ptr) [Using %rcx here, it was tmp in incoming? No, incoming tmp is %rcx. So move %rcx to %rdx? No, %rdx is B.
    #    Incoming:
    #    %rsi: A
    #    %rdx: B
    #    %rcx: tmp
    #    %r8: x
    #    %r9: y
    #
    #    So:
    #    A_ptr = %rax (movq %rsi, %rax)
    #    B_ptr = %rcx (movq %rdx, %rcx)
    #    tmp_ptr = %rdx? No, %rdx is B.
    #    Let's use:
    #    A_ptr: %rax
    #    B_ptr: %rcx
    #    tmp_ptr: %r11 (caller-saved)
    #    y_ptr: %rbx (callee-saved, from %r9)
    #
    #    Setup:
    #    movq %rsi, %rax  # A
    #    movq %rdx, %rcx  # B
    #    movq %rcx? No, incoming tmp is in %rcx.
    #    Wait, if I move %rdx to %rcx, I overwrite %rcx (which is tmp).
    #    So I must save tmp first.
    #    movq %rcx, %r11  # tmp_ptr
    #    movq %rdx, %rcx  # B_ptr
    #    movq %r9, %rbx   # y_ptr (save %rbx first!)
    #
    #    Order of operations in prologue:
    #    1. Push callee-saved: rbx, r12, r13, r14, r15
    #    2. Save n: movq %rdi, %r12
    #    3. Save base_x: movq %r8, %r14
    #    4. Save tmp_ptr: movq %rcx, %r11
    #    5. Move B to B_ptr: movq %rdx, %rcx
    #    6. Move A to A_ptr: movq %rsi, %rax
    #    7. Save y to y_ptr: movq %r9, %rbx
    #    8. Calculate stride: leaq? No, `movq %r12, %r13; salq $3, %r13`
    #    9. Outer loop counter: movq %r12, %r15
    #    10. Load alpha/beta: movsd %xmm0, %xmm2; movsd %xmm1, %xmm3
    #
    # Now for the loops.
    #
    # Outer Loop:
    #   # Setup inner loop
    #   movq %r14, %rax? No, %rax is A_ptr.
    #   x_ptr is needed. Let's use %r10 for x_ptr.
    #   movq %r14, %r10
    #   
    #   # Zero accumulators
    #   xorpd %xmm4, %xmm4  # acc_A
    #   xorpd %xmm5, %xmm5  # acc_B
    #   
    #   # Inner loop counter
    #   movq %r12, %r11? No, %r11 is tmp_ptr.
    #   Use %r10? No, %r10 is x_ptr.
    #   Use %rax? No, %rax is A_ptr.
    #   I need a counter. Let's use %r10 for counter and keep x_ptr in %r14 (base) and re-load?
    #   Or use %rax for A_ptr, %rcx for B_ptr, %r11 for tmp_ptr, %rbx for y_ptr.
    #   I have %r14 (base_x), %r12 (n), %r13 (stride), %r15 (outer count).
    #   I can use %r8 for inner loop counter? %r8 was x, but I moved x to %r14. So %r8 is free.
    #   Let's use %r8 for inner loop count.
    #   And use %r9 for x_ptr? %r9 was y, moved to %rbx. So %r9 is free.
    #   
    #   Revised Inner Loop Registers:
    #   %rax: A_ptr
    #   %rcx: B_ptr
    #   %r11: tmp_ptr (not used in inner loop, only for store at end? No, tmp store is after inner loop)
    #   %rbx: y_ptr (not used in inner loop)
    #   %r9: x_ptr (current)
    #   %r8: inner loop counter (n)
    #   
    #   Inner Loop:
    #   cmpq $2, %r8
    #   jb .tail
    #   .loop:
    #     # Load x
    #     movupd (%r9), %xmm0
    #     # Load A
    #     movupd (%rax), %xmm1
    #     # Load B
    #     movupd (%rcx), %xmm6
    #     # Multiply A * x
    #     mulpd %xmm0, %xmm1
    #     # Multiply B * x
    #     mulpd %xmm0, %xmm6
    #     # Accumulate
    #     addpd %xmm1, %xmm4
    #     addpd %xmm6, %xmm5
    #     # Advance
    #     addq $16, %r9
    #     addq $16, %rax
    #     addq $16, %rcx
    #     subq $2, %r8
    #     cmpq $2, %r8
    #     jae .loop
    #   .tail:
    #     # If odd, handle 1 element
    #     # %r8 is either 0 or 1?
    #     # If original n was odd, vector loop runs n/2 times, leaving 1.
    #     # If original n was even, vector loop runs n/2 times, leaving 0.
    #     # So if %r8 == 1, do scalar.
    #     cmpq $1, %r8
    #     jne .done_inner
    #     # Scalar tail
    #     movsd (%r9), %xmm0
    #     movsd (%rax), %xmm1
    #     movsd (%rcx), %xmm6
    #     mulsd %xmm0, %xmm1
    #     mulsd %xmm0, %xmm6
    #     # Add to low part of accumulators
    #     addsd %xmm1, %xmm4
    #     addsd %xmm6, %xmm5
    #     # Advance pointers by 8
    #     addq $8, %r9
    #     addq $8, %rax
    #     addq $8, %rcx
    #   .done_inner:
    #     # Reduce acc_A (%xmm4) and acc_B (%xmm5)
    #     # acc_A = [sum_lo, sum_hi]
    #     movhlps %xmm4, %xmm7
    #     addsd %xmm7, %xmm4
    #     # acc_B
    #     movhlps %xmm5, %xmm7
    #     addsd %xmm7, %xmm5
    #     
    #     # Compute y[i] = alpha * tmp_i + beta * y_i
    #     # tmp_i is in %xmm4 (low double)
    #     # y_i (dot product of B) is in %xmm5 (low double)
    #     
    #     # Store tmp[i]
    #     movsd %xmm4, (%r11)
    #     
    #     # Compute alpha * tmp_i
    #     mulsd %xmm2, %xmm4  # %xmm4 now holds alpha * tmp_i
    #     # Compute beta * y_i
    #     mulsd %xmm3, %xmm5  # %xmm5 now holds beta * y_i
    #     # Add
    #     addsd %xmm5, %xmm4  # %xmm4 now holds result
    #     
    #     # Store y[i]
    #     movsd %xmm4, (%rbx)
    #     
    #     # Advance outer loop pointers
    #     addq %r13, %rax
    #     addq %r13, %rcx
    #     addq %r13, %r11
    #     addq %r13, %rbx
    #     
    #     # Decrement outer counter
    #     decq %r15
    #     jnz .outer_loop
    #
    # Epilogue:
    # popq %r15
    # popq %r14
    # popq %r13
    # popq %r12
    # popq %rbx
    # ret
    #
    # Let's double check register clobbering.
    # Clobbered GPRs: %rax, %rcx, %rdx (B moved to rcx, but %rdx was B, so %rdx is free now? No, I used %rdx to move to %rcx. %rdx itself is not used after that?
    # Wait.
    # movq %rdx, %rcx. This uses %rdx as source. %rdx is not modified.
    # So %rdx is free.
    #
    # Clobbered XMMs: %xmm0, %xmm1, %xmm4, %xmm5, %xmm6, %xmm7.
    # %xmm2, %xmm3 hold alpha/beta.
    #
    # Are %xmm0, %xmm1 caller-saved? Yes.
    # Are %xmm4, %xmm5, %xmm6, %xmm7 caller-saved? Yes.
    # So I don't need to save them.
    #
    # One detail: `movhlps` requires source and destination to be the same register?
    # Syntax: `movhlps src, dst` moves high 64 bits of src to low 64 bits of dst.
    # `movhlps %xmm4, %xmm7` moves high of %xmm4 to low of %xmm7. Correct.
    #
    # One more check: `addsd` adds low double.
    # `addsd %xmm7, %xmm4` adds low of %xmm7 to low of %xmm4.
    # Since %xmm7 low is the high part of original %xmm4, and high part of %xmm7 is garbage (doesn't matter), this correctly sums the two lanes.
    #
    # What about alignment?
    # `movupd` and `movsd` (scalar load) handle unaligned.
    # `mulpd` and `addpd` are fine.
    #
    # What if n=0?
    # Prompt says "n is at least 1". So no need to handle n=0.
    #
    # What if n is very large?
    # Loops handle it.
    #
    # Let's verify the stack offsets if I needed them.
    # I don't need stack for arguments anymore because I identified the registers correctly.
    #
    # Final check on argument mapping:
    # `void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)`
    #
    # 1. n: %rdi
    # 2. alpha: %xmm0
    # 3. beta: %xmm1
    # 4. A: %rsi
    # 5. B: %rdx
    # 6. tmp: %rcx
    # 7. x: %r8
    # 8. y: %r9
    #
    # This matches my code setup.
    #
    # Code structure:
    #
    # .globl gesummv
    # .type gesummv, @function
    # gesummv:
    #   pushq %rbx
    #   pushq %r12
    #   pushq %r13
    #   pushq %r14
    #   pushq %r15
    #   
    #   movq  %rdi, %r12
    #   movq  %r8, %r14
    #   movq  %rcx, %r11   # tmp
    #   movq  %rdx, %rcx   # B
    #   movq  %rsi, %rax   # A
    #   movq  %r9, %rbx    # y
    #   
    #   movq  %r12, %r13
    #   salq  $3, %r13
    #   
    #   movq  %r12, %r15
    #   
    #   movsd %xmm0, %xmm2 # alpha
    #   movsd %xmm1, %xmm3 # beta
    #
    # .outer_loop:
    #   movq  %r14, %r9    # x_ptr
    #   movq  %r12, %r8    # inner_count
    #   xorpd %xmm4, %xmm4 # acc_A
    #   xorpd %xmm5, %xmm5 # acc_B
    #   
    #   # Inner Vector Loop
    #   cmpq  $2, %r8
    #   jb    .inner_tail
    # .inner_loop:
    #   movupd (%r9), %xmm0
    #   movupd (%rax), %xmm1
    #   movupd (%rcx), %xmm6
    #   mulpd  %xmm0, %xmm1
    #   mulpd  %xmm0, %xmm6
    #   addpd  %xmm1, %xmm4
    #   addpd  %xmm6, %xmm5
    #   addq   $16, %r9
    #   addq   $16, %rax
    #   addq   $16, %rcx
    #   subq   $2, %r8
    #   cmpq   $2, %r8
    #   jae    .inner_loop
    #
    # .inner_tail:
    #   cmpq  $1, %r8
    #   jne   .inner_done
    #   movsd  (%r9), %xmm0
    #   movsd  (%rax), %xmm1
    #   movsd  (%rcx), %xmm6
    #   mulsd  %xmm0, %xmm1
    #   mulsd  %xmm0, %xmm6
    #   addsd  %xmm1, %xmm4
    #   addsd  %xmm6, %xmm5
    #   # No need to advance pointers as we are done with inner loop
    #
    # .inner_done:
    #   # Reduce
    #   movhlps %xmm4, %xmm7
    #   addsd   %xmm7, %xmm4
    #   movhlps %xmm5, %xmm7
    #   addsd   %xmm7, %xmm5
    #   
    #   # Store tmp
    #   movsd   %xmm4, (%r11)
    #   
    #   # Compute result
    #   mulsd   %xmm2, %xmm4
    #   mulsd   %xmm3, %xmm5
    #   addsd   %xmm5, %xmm4
    #   
    #   # Store y
    #   movsd   %xmm4, (%rbx)
    #   
    #   # Advance outer
    #   addq    %r13, %rax
    #   addq    %r13, %rcx
    #   addq    %r13, %r11
    #   addq    %r13, %rbx
    #   
    #   decq    %r15
    #   jnz     .outer_loop
    #
    #   popq    %r15
    #   popq    %r14
    #   popq    %r13
    #   popq    %r12
    #   popq    %rbx
    #   ret
    # .size gesummv, .-gesummv

    .text
    .globl gesummv
    .type  gesummv, @function
gesummv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Argument mapping fix:
    # %rdi: n
    # %xmm0: alpha
    # %xmm1: beta
    # %rsi: A
    # %rdx: B
    # %rcx: tmp
    # %r8: x
    # %r9: y

    movq    %rdi, %r12    # n
    movq    %r8, %r14     # base_x
    movq    %rcx, %r11    # tmp_ptr
    movq    %rdx, %rcx    # B_ptr
    movq    %rsi, %rax    # A_ptr
    movq    %r9, %rbx     # y_ptr

    movq    %r12, %r13
    salq    $3, %r13      # stride_bytes

    movq    %r12, %r15    # outer_loop_counter

    movsd   %xmm0, %xmm2  # alpha
    movsd   %xmm1, %xmm3  # beta

.outer_loop:
    movq    %r14, %r9     # x_ptr
    movq    %r12, %r8     # inner_loop_counter
    xorpd   %xmm4, %xmm4  # acc_A
    xorpd   %xmm5, %xmm5  # acc_B

    # Inner Vector Loop (2 doubles per iteration)
    cmpq    $2, %r8
    jb      .inner_tail

.inner_loop:
    movupd  (%r9), %xmm0
    movupd  (%rax), %xmm1
    movupd  (%rcx), %xmm6
    mulpd   %xmm0, %xmm1
    mulpd   %xmm0, %xmm6
    addpd   %xmm1, %xmm4
    addpd   %xmm6, %xmm5
    addq    $16, %r9
    addq    $16, %rax
    addq    $16, %rcx
    subq    $2, %r8
    cmpq    $2, %r8
    jae     .inner_loop

.inner_tail:
    cmpq    $1, %r8
    jne     .inner_done

    # Scalar tail (1 element)
    movsd   (%r9), %xmm0
    movsd   (%rax), %xmm1
    movsd   (%rcx), %xmm6
    mulsd   %xmm0, %xmm1
    mulsd   %xmm0, %xmm6
    addsd   %xmm1, %xmm4
    addsd   %xmm6, %xmm5

.inner_done:
    # Horizontal reduction
    movhlps %xmm4, %xmm7
    addsd   %xmm7, %xmm4
    movhlps %xmm5, %xmm7
    addsd   %xmm7, %xmm5

    # tmp[i] = dot_A
    movsd   %xmm4, (%r11)

    # y[i] = alpha * dot_A + beta * dot_B
    mulsd   %xmm2, %xmm4
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4

    movsd   %xmm4, (%rbx)

    # Advance outer loop pointers
    addq    %r13, %rax
    addq    %r13, %rcx
    addq    %r13, %r11
    addq    %r13, %rbx

    decq    %r15
    jnz     .outer_loop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size gesummv, .-gesummv
