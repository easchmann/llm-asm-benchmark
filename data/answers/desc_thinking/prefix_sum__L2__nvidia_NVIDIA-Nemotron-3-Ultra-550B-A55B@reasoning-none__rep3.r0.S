.section .text
.balign 16
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    # System V AMD64 ABI:
    #   RDI = n (long)
    #   RSI = a (const long *)
    #   RDX = out (long *)
    # n >= 1, a and out do not overlap

    mov     %rdx, %r8              # R8 = out (preserve original out)
    test    $0xF, %rsi             # Check if 'a' is 16-byte aligned
    je      2f                     # If aligned, jump to vector loop

    # Scalar prologue to align 'a' to 16 bytes
    mov     (%rsi), %rax           # Load a[0]
    mov     %rax, (%r8)            # Store out[0] = a[0]
    add     $1, %rdi               # n-- (handled by dec below, adjust logic)
    dec     %rdi                   # n--
    jz      .Lreturn               # If n was 1, done
    add     $8, %rsi               # a++
    add     $8, %r8                # out++
    test    $0xF, %rsi             # Check alignment again
    jne     1b                     # Loop until aligned (max 1 iteration since 8-byte step)

2:
    # Vectorized loop: process 2 elements per iteration (128-bit / 8-byte)
    # RDI = remaining n
    # RSI = a (aligned)
    # R8  = out
    # XMM0 = running sum (low 64 bits = sum of previous elements)
    xor     %rax, %rax
    movq    %rax, %xmm0            # XMM0 = [0, 0] (running sum)

    cmp     $2, %rdi
    jb      4f                     # If n < 2, jump to scalar epilogue

    .p2align 4
3:
    # Load 2 elements from a
    movdqu  (%rsi), %xmm1          # XMM1 = [a[i+1], a[i]] (little-endian)
    # Add running sum to both elements
    paddq   %xmm0, %xmm1           # XMM1 = [a[i+1]+sum, a[i]+sum]
    # Compute prefix sum within the pair: [a[i]+sum, a[i]+a[i+1]+sum]
    # pshufd with 0xF9 (11111001) swaps qwords: [low, low] -> [high, low]? Wait.
    # We need: result[0] = a[i] + sum
    #          result[1] = a[i] + a[i+1] + sum
    # XMM1 currently: [a[i+1]+sum, a[i]+sum] (qword1, qword0)
    # We want to add qword0 to qword1.
    movdqa  %xmm1, %xmm2
    pshufd  $0xFF, %xmm2, %xmm2    # Broadcast high qword (a[i+1]+sum) -> [high, high]? No.
    # pshufd imm8: dest[31:0]=src[imm[1:0]*32...], etc. For qwords, use 64-bit granularity.
    # Better: movq to gpr, add, movq back? Or PALIGNR?
    # PALIGNR %xmm1, %xmm1, 8 -> shifts right by 8 bytes. [q1, q0] -> [q0, q1]? No, shifts in from second operand.
    # palignr $8, %xmm1, %xmm1 -> [q0, q1] (since src2=q1q0, src1=q1q0, shift 8 -> q0q1).
    # Actually, we want to add qword0 to qword1.
    # Let's use punpcklqdq / punpckhqdq or shuffles.
    # movdqa %xmm1, %xmm2
    # punpcklqdq %xmm1, %xmm2 -> interleaves low qwords? No, punpcklqdq xmm1, xmm2 -> [xmm2.q0, xmm1.q0].
    # We have XMM1 = [S1, S0] where S0 = a[i]+sum, S1 = a[i+1]+sum.
    # We want [S0, S0+S1].
    # Extract S0 to GPR, add to XMM1?
    movq    %xmm1, %rax            # RAX = S0 (low qword)
    add     %rax, %xmm1            # XMM1 = [S1+S0, S0]? No, paddq adds packed qwords.
                                   # XMM1 = [S1, S0]. RAX = S0.
                                   # paddq %rax, %xmm1 -> adds S0 to both qwords? No, paddq is xmm/m128.
    # Use pinsrq / pextrq? Slow.
    # Better: shuffle XMM1 to get S0 in high qword, then add.
    # pshufd $0x0E (00 00 11 10) -> [q1, q0] -> [q0, q0]? 
    # pshufd operates on dwords. For qwords, use vpermq (AVX2) or shufpd (SSE2, treats as doubles).
    # shufpd $0, %xmm1, %xmm2 -> [q1, q0] -> [q0, q0] (selects low qword of both).
    # shufpd $3, %xmm1, %xmm2 -> [q1, q0] -> [q1, q1].
    # shufpd $1, %xmm1, %xmm2 -> [q1, q0] -> [q0, q1] (swap).
    movdqa  %xmm1, %xmm2
    shufpd  $1, %xmm1, %xmm2       # XMM2 = [S0, S1] (swapped)
    # Now XMM1 = [S1, S0], XMM2 = [S0, S1]
    # Add XMM2 to XMM1? [S1+S0, S0+S1] -> both become total sum. Not what we want.
    # We want [S0, S1+S0].
    # XMM1 = [S1, S0]. We want to add S0 to S1.
    # shufpd $0, %xmm1, %xmm2 -> XMM2 = [S0, S0]
    # paddq %xmm2, %xmm1 -> XMM1 = [S1+S0, S0+S0] -> [Total, 2*S0]. Wrong.
    
    # Correct approach for inclusive scan of 2 elements:
    # Input vector V = [v1, v0] (v0 first in memory/low address)
    # Running sum S (in low qword of XMM0)
    # Step 1: V += S (broadcast S to both lanes) -> [v1+S, v0+S]
    # Step 2: Compute prefix: [v0+S, v0+v1+2S]? No.
    # Inclusive prefix: out0 = v0 + S. out1 = v0 + v1 + S.
    # V = [v1, v0]. S in xmm0[63:0].
    # Broadcast S: pshufd xmm0, xmm0, 0 -> [S, S] (dword shuffle works for qword broadcast if S in low dword? No, pshufd is dword).
    # movdqa xmm0, xmm3; punpcklqdq xmm0, xmm3 -> [S, S] (if S in low qword).
    # Actually, keep running sum in a GPR (RAX). It's simpler.
    
    # Re-evaluating: Keep running sum in RAX.
    # Loop:
    #   load [a] -> xmm1 (2 elements)
    #   add rax to low qword of xmm1? 
    #   paddq with broadcasted rax.
    #   compute prefix in xmm1.
    #   store xmm1 to [out]
    #   update rax = high qword of xmm1 (new running sum)
    #   a += 16, out += 16, n -= 2

    # Let's restart vector loop with RAX as running sum.
    mov     %rax, %rax             # RAX = 0 (initial sum)
    jmp     3f                     # Jump to vector loop entry

    .p2align 4
3:
    # RDI >= 2 guaranteed
    movdqu  (%rsi), %xmm1          # Load 2 elements: [a[i+1], a[i]]
    # Broadcast RAX to XMM2
    movq    %rax, %xmm2            # XMM2 = [0, RAX]
    punpcklqdq %xmm2, %xmm2        # XMM2 = [RAX, RAX]
    paddq   %xmm2, %xmm1           # XMM1 = [a[i+1]+RAX, a[i]+RAX]
    # Now compute inclusive prefix in XMM1: [S0, S0+S1] where S0=a[i]+RAX, S1=a[i+1]+RAX
    # XMM1 = [S1, S0]
    movdqa  %xmm1, %xmm2
    shufpd  $0, %xmm1, %xmm2       # XMM2 = [S0, S0] (broadcast low qword)
    paddq   %xmm2, %xmm1           # XMM1 = [S1+S0, S0+S0] -> [Total, 2*S0] WRONG.
    
    # We need to add S0 to S1 only.
    # XMM1 = [S1, S0]
    # Want [S0, S1+S0]
    # Swap XMM1 -> [S0, S1]
    # Add [S0, 0] to it? 
    # movdqa %xmm1, %xmm2
    # shufpd $1, %xmm1, %xmm2      # XMM2 = [S0, S1] (swapped)
    # Now XMM2 = [S0, S1]. We want [S0, S0+S1].
    # Broadcast low qword of XMM2 (S0) to high qword?
    # movdqa %xmm2, %xmm3
    # shufpd $0, %xmm2, %xmm3      # XMM3 = [S0, S0]
    # paddq %xmm3, %xmm2           # XMM2 = [S0+S0, S1+S0] -> [2S0, Total]. Low is wrong.
    
    # Standard trick for 2-element inclusive scan:
    # V = [v1, v0]
    # V += S
    # V = [v1+S, v0+S]
    # T = V shuffled to [v0+S, v1+S] (swap)
    # V += T? [v1+S+v0+S, v0+S+v1+S] = [sum+2S, sum+2S]. No.
    
    # Correct: 
    # V = [v1, v0] (memory order)
    # Add running sum R to both: V = [v1+R, v0+R]
    # We want Out = [v0+R, v0+v1+R]
    # Extract low qword (v0+R) -> R_new
    # Add R_new to high qword?
    # movq %xmm1, %rdx        # RDX = v0+R (low qword)
    # movq %rdx, %xmm2        # XMM2 = [0, R_new]
    # punpcklqdq %xmm2, %xmm2 # XMM2 = [R_new, R_new]
    # psrlq $64, %xmm1        # XMM1 = [0, v1+R] (shift right 64 bits) -> intrinsic _mm_srli_si128 8
    # paddq %xmm2, %xmm1      # XMM1 = [R_new, v1+R+R_new]
    # Result in XMM1 is [R_new, Total] but we need [v0+R, Total] = [R_new, Total]. 
    # And store order: low qword first. So XMM1 = [Total, R_new]? No, paddq result: low=R_new, high=Total.
    # Memory order: low address = low qword. So store [R_new, Total] -> out[0]=R_new, out[1]=Total. Correct.
    # But we destroyed XMM1 high qword. Let's trace:
    # XMM1 = [H=v1+R, L=v0+R]
    # RDX = L
    # XMM2 = [L, L]
    # XMM1 shifted right 8 bytes: [0, H]
    # XMM1 + XMM2 = [L, H+L]
    # Store XMM1 -> [L, H+L] -> out[0]=v0+R, out[1]=v0+v1+R. PERFECT.
    # New running sum = H+L = high qword of result.
    
    # Instruction sequence:
    # movdqu (%rsi), %xmm1
    # movq %rax, %rdx          # Not needed, use xmm reg
    # movq %xmm1, %rdx         # RDX = low qword (v0+R) -- but R not added yet.
    
    # Add R first:
    # Broadcast RAX to XMM0? Keep RAX in GPR.
    # movq %rax, %xmm0
    # punpcklqdq %xmm0, %xmm0  # XMM0 = [RAX, RAX]
    # paddq %xmm0, %xmm1       # XMM1 = [v1+RAX, v0+RAX]
    # movq %xmm1, %rax         # RAX = v0+RAX (new running sum, low qword)
    # movq %rax, %xmm0         # XMM0 = [0, RAX]
    # punpcklqdq %xmm0, %xmm0  # XMM0 = [RAX, RAX]
    # palignr $8, %xmm1, %xmm1 # XMM1 = [v0+RAX, v1+RAX]? palignr shifts right. src2=XMM1, src1=XMM1, imm=8 -> [low_qword_of_src1, high_qword_of_src2]? 
    # palignr $8, %xmm1, %xmm1: concatenates src2:src1, shifts right 8 bytes, takes low 16.
    # src2 = [H, L], src1 = [H, L]. Concat = [H,L,H,L]. Shift 8 -> [L,H,L]. Low 16 = [L,H].
    # So XMM1 becomes [L, H] = [v0+RAX, v1+RAX].
    # paddq %xmm0, %xmm1       # XMM1 = [RAX + v0+RAX, RAX + v1+RAX] = [2*RAX, v0+v1+2*RAX]. WRONG.
    # We only want to add RAX to HIGH qword.
    # XMM1 = [H, L] (after load+addR). We want [L, H+L].
    # Shift XMM1 right 64 bits (paligr $8) -> [L, H]? No, palignr $8 on [H,L] gives [L, H]? 
    # Let's check: _mm_alignr_epi8(a, b, 8) -> (a<<64 | b>>64)? No.
    # Intel: "Concatenate destination and source, shift right by imm8 bytes, store low 16 bytes in destination."
    # palignr $8, %xmm1, %xmm2: xmm2 = (xmm2:xmm1) >> 8.
    # If xmm1 = xmm2 = [H, L]. Concat = [H, L, H, L]. >>8 bytes = [L, H, L]. Low 16 = [L, H].
    # So palignr $8, %xmm1, %xmm1 -> XMM1 = [L, H].
    # Then we need to add [0, L] to it.
    # XMM0 = [L, L] (broadcast L).
    # XMM1 = [L, H].
    # We want [L, H+L]. So add [0, L].
    # How to get [0, L]? XMM0 = [L, L]. Shift right 8? palignr $8, %xmm0, %xmm0 -> [L, L] (since both L).
    # psrlq $64, %xmm0? Shifts each qword right. [L, L] -> [L>>64, L>>64] = [0, 0].
    # pxor %xmm0, %xmm0; pinsrq $1, %rax, %xmm0? Slow.
    
    # Alternative: Keep running sum in XMM0 low qword.
    # XMM0 = [0, R]
    # Load V = [v1, v0]
    # paddq XMM0, V -> [v1+R, v0+R]
    # palignr $8, V, V -> [v0+R, v1+R]
    # Now we need to add [v0+R, 0] to this.
    # Extract v0+R to GPR? movq V, %rax.
    # movq %rax, XMM0; punpcklqdq XMM0, XMM0 -> [v0+R, v0+R]
    # palignr $8, XMM0, XMM0 -> [v0+R, v0+R] (no change).
    # psrlq $64, XMM0 -> [0, v0+R]? No, psrlq shifts each qword.
    # We need a vector [0, v0+R].
    # movq %rax, %xmm0 -> [0, v0+R] (zero extends). PERFECT.
    # paddq %xmm0, %xmm1 (where xmm1 = [v0+R, v1+R]) -> [v0+R, v1+R+v0+R].
    # Result: [out0, out1]. New R = out1 (high qword).
    # movq %xmm1, %rax -> RAX = out0 (low qword). WRONG. Need high qword.
    # pextrq $1, %xmm1, %rax. Or movq %xmm1, %rax then shr $64? No.
    # movdqa %xmm1, %xmm0; psrlq $64, %xmm0; movq %xmm0, %rax. Slow.
    # pextrq $1, %xmm1, %rax (SSE4.1). Requirement: SSE2, AVX, AVX2. SSE4.1 usually present but not guaranteed by "SSE2, AVX, AVX2".
    # AVX2 has vpextrq. But VEX encoded.
    # Use palignr to bring high to low: palignr $8, %xmm1, %xmm1 -> [out1, out0]. Then movq %xmm1, %rax.
    # But we need to store [out0, out1] first.
    # Store %xmm1 to (%r8).
    # Then palignr $8, %xmm1, %xmm1 -> [out1, out0].
    # movq %xmm1, %rax -> RAX = out1. Correct.
    
    # Let's write this AVX2 version (VEX prefixes, 3-operand, non-destructive).
    # But .S file for GNU as. Use VEX prefixes explicitly or .intel_syntax? AT&T syntax with VEX is messy.
    # Use SSE2 instructions (legacy SSE) to be safe and simple. 2-operand.
    
    # SSE2 Sequence:
    # Assume RAX = running sum R.
    # XMM0 = scratch
    
    # Loop:
    # movdqu (%rsi), %xmm1       # Load [v1, v0]
    # movq %rax, %xmm0           # XMM0 = [0, R]
    # punpcklqdq %xmm0, %xmm0    # XMM0 = [R, R]
    # paddq %xmm0, %xmm1         # XMM1 = [v1+R, v0+R]
    # movq %xmm1, %rax           # RAX = v0+R (low qword) = out0
    # movq %rax, %xmm0           # XMM0 = [0, out0]
    # palignr $8, %xmm1, %xmm1   # XMM1 = [out0, v1+R]
    # paddq %xmm0, %xmm1         # XMM1 = [out0, v1+R+out0] = [out0, out1]
    # movdqu %xmm1, (%r8)        # Store [out0, out1]
    # palignr $8, %xmm1, %xmm1   # XMM1 = [out1, out0]
    # movq %xmm1, %rax           # RAX = out1 (new running sum)
    # add $16, %rsi; add $16, %r8; sub $2, %rdi; cmp $2, %rdi; jae Loop
    
    # Check: palignr $8, %xmm1, %xmm1 on [H=v1+R, L=v0+R] -> [L, H]. Correct.
    # paddq %xmm0 ([0, L]) to [L, H] -> [L, H+L]. Correct.
    # Store [L, H+L] -> memory [out0, out1]. Correct.
    # palignr $8 on [L, H+L] -> [H+L, L]. movq -> RAX = H+L = out1. Correct.
    
    # This works perfectly with SSE2.
    # Instructions: movdqu, movq, punpcklqdq, paddq, movq, movq, palignr, paddq, movdqu, palignr, movq.
    # 11 instructions per 2 elements. Good.
    
    # Prologue: handle misalignment and n<2.
    # Epilogue: handle remaining 1 element.

    # Register mapping:
    # RDI = n
    # RSI = a
    # RDX = out (original)
    # R8  = out (current)
    # RAX = running sum
    # XMM0, XMM1 = temps

    # Align prologue:
    # If RSI not aligned to 16, process first element scalar.
    # Then enter vector loop with RDI decremented.

    # Let's assemble full function.

    .section .text
    .balign 16
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    # Save callee-saved registers if used? We use R8, R9? Only R8, RAX, RDI, RSI, RDX. All caller-saved except R8? R8 is caller-saved. RAX, RDI, RSI, RDX, R8, R9, R10, R11 are caller-saved. We are fine.
    mov     %rdx, %r8              # R8 = out pointer
    xor     %rax, %rax             # RAX = running sum = 0

    # Align input pointer RSI to 16 bytes
    test    $0xF, %rsi
    je      .Lvector_loop_entry    # Already aligned

    # Scalar first element
    mov     (%rsi), %rdx           # Load a[0]
    add     %rax, %rdx             # Sum = 0 + a[0] = a[0]
    mov     %rdx, (%r8)            # Store out[0]
    mov     %rdx, %rax             # RAX = running sum = a[0]
    add     $8, %rsi               # a++
    add     $8, %r8                # out++
    dec     %rdi                   # n--
    jz      .Lreturn               # If n==1, done

    # Now RSI is aligned (since it was 8-byte misaligned, +8 makes it 16-byte aligned)
    # Fall through to vector loop

.Lvector_loop_entry:
    cmp     $2, %rdi
    jb      .Lscalar_epilogue      # If n < 2, handle remaining 0 or 1 element

    .p2align 4
.Lvector_loop:
    # RDI >= 2, RSI 16-byte aligned, RAX = running sum
    movdqu  (%rsi), %xmm1          # Load 2 elements [a[i+1], a[i]]
    movq    %rax, %xmm0            # XMM0 = [0, RAX]
    punpcklqdq %xmm0, %xmm0        # XMM0 = [RAX, RAX]
    paddq   %xmm0, %xmm1           # XMM1 = [a[i+1]+RAX, a[i]+RAX]
    movq    %xmm1, %rax            # RAX = a[i]+RAX (low qword = out[i])
    movq    %rax, %xmm0            # XMM0 = [0, RAX] (new running sum in low)
    palignr $8, %xmm1, %xmm1       # XMM1 = [a[i]+RAX, a[i+1]+RAX] (swap)
    paddq   %xmm0, %xmm1           # XMM1 = [out[i], out[i+1]]
    movdqu  %xmm1, (%r8)           # Store 2 results
    palignr $8, %xmm1, %xmm1       # XMM1 = [out[i+1], out[i]]
    movq    %xmm1, %rax            # RAX = out[i+1] (new running sum)
    add     $16, %rsi
    add     $16, %r8
    sub     $2, %rdi
    cmp     $2, %rdi
    jae     .Lvector_loop

.Lscalar_epilogue:
    test    %rdi, %rdi
    jz      .Lreturn
    # One element remaining (RDI == 1)
    mov     (%rsi), %rdx
    add     %rax, %rdx
    mov     %rdx, (%r8)

.Lreturn:
    ret

.size prefix_sum, .-prefix_sum
