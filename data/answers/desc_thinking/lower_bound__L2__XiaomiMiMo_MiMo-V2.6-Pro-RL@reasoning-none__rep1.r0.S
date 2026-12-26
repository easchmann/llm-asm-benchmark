.intel_syntax noprefix
.text
.globl lower_bound
.type lower_bound, @function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# Arguments (System V AMD64 ABI):
#   rdi = n          (number of elements in sorted)
#   rsi = sorted     (pointer to sorted array of long)
#   rdx = q          (number of query keys)
#   rcx = keys       (pointer to query keys array)
#   r8  = idx        (pointer to output index array)

lower_bound:
    push rbp
    mov  rbp, rsp
    push rbx
    push r12
    push r13

    mov  r12, rcx            # r12 = keys base pointer (loop invariant)
    mov  r13, r8             # r13 = idx base pointer (loop invariant)
    mov  r9,  rdx            # r9 = q counter

.main_loop:
    # Check alignment of keys pointer and q count to decide strategy
    mov  rax, r12
    test rax, 31
    jnz  .scalar             # If keys not 32-byte aligned, use scalar
    
    cmp  r9, 4
    jb   .scalar             # If remaining q < 4, use scalar

    # We can process 4 keys at a time using AVX
    # Load 4 keys (long from keys[t..t+3])
    vmovdqu ymm10, [r12]     # ymm10 = 4 keys (keys_t, keys_t+1, keys_t+2, keys_t+3)

    # Initialize fractional index accumulator (val = 0.0)
    # or previous computed index for interpolation
    # We will use the first vectorized lower_bound to determine the range.
    
    # For the purpose of simplifying scatter and inter-lane math without AVX-512,
    # we will run the binary search for each of the 4 elements independently
    # in a vectorized fashion (SIMD lanes are independent).
    
    # Lanes 0..3 hold independent binary search bounds for 4 keys.

    # Initialize lo = 0 (ymm0), hi = n (ymm1)
    # These are integer values but stored in FP registers for scaling/ops? 
    # Actually standard binary search uses integer ops on GPRs or int SIMD.

    vpxor ymm0, ymm0, ymm0               # ymm0 = lo = 0
    vpbroadcastq ymm1, rdi               # ymm1 = hi = n

    # Generate lane indices [0, 1, 2, 3] to calculate offsets later
    vpcmpeqd ymm31, ymm31, ymm31         # ymm31 = all 1s
    vpsllq ymm30, ymm31, 63              # ymm30 = [1<<63] (sign bit mask)
    vpsrlq ymm29, ymm31, 62              # ymm29 = [3]
    # Lane Index i = [0, 1, 2, 3]
    # Construct i: vpbroadcastq + add? 
    # We can just compute offsets on GPR when saving.
    # But we need sorted offset per lane.

    # Binary Search
    # while (n > 0) -> while (hi - lo > 0)

.vxm_bs_loop:
    vpsubq ymm2, ymm1, ymm0              # ymm2 = len = hi - lo
    vptest ymm2, ymm2
    jz   .vxm_bs_done                    # If all lanes empty (y=0), exit
                                         # PTEST: ZF=1 if (~y & x) == 0. 
                                         # Here: (~0 & len) == 0 if len == 0.
                                         # Wait. vptest ymm2, ymm2. 
                                         # ZF = (ymm2 AND ymm2) == 0 -> implies ymm2 == 0.
                                         # If ANY lane has len > 0, we continue.
                                         # This requires converged loop.
    
    # len = min(len, 32)
    # We can actually vectorize the step size calculation.
    # step = (len - 1) >> 3
    # step = max(step, 1)
    
    # AVX2 lacks signed compare for int64? Yes it does (vpcmpgtq).
    # But we are using shift for min(len, 32):
    # step = len >> 5 (div by 32)
    # if (step == 0) step = 1
    
    vpsrlq ymm3, ymm2, 5                 # ymm3 = len >> 5 (unsigned shift)
    vpcmpeqq ymm4, ymm3, ymm31           # Wait, ymm31 is all 1s. 
                                         # Compare step == 0?
    vpxor ymm31, ymm31, ymm31            # ymm31 = 0. Reuse var semantics.
    vpcmpeqq ymm4, ymm3, ymm31           # ymm4 = (step == 0) ? 0xFF.. : 0
    vpor ymm3, ymm3, ymm4                # step = max(step, 1) -- (OR 1 if 0)
    
    # probe = lo + step
    vaddq ymm5, ymm0, ymm3               # ymm5 = probe

    # Load sorted[probe] for each lane.
    # sorted base = rsi.
    # offset = probe * 8.
    
    # We must gather 64-bit integers. AVX2 has vpgatherqq!
    vpcmpeqq ymm8, ymm8, ymm8            # ymm8 = -1 (mask)
    vpcmpeqq ymm9, ymm9, ymm9            # ymm9 = -1 (mask)
    
    # Scale factor 8
    # vpgatherqq ymm6, [rsi + ymm5*scale], ymm8
    # Syntax: vgatherqq ymm1, vm64y, ymm2
    # vm64y = [base + ymm5 * 8]
    # Note: AVX2 gather is legal.
    
    vpxor ymm6, ymm6, ymm6               # Clear result
    vpxor ymm8, ymm8, ymm8               # Clear mask (must be 0 for macc, then updated to -1?)
    # Actually vpgatherqq dest, vm64y, mask.
    # The result is stored in dest. The mask determines which elements to load.
    # Elements not loaded remain zero (or undefined? "the corresponding elements in the destination vector are set to 0"). 
    # So we must initialize mask to all 1s (-1).
    
    vpcmpeqq ymm8, ymm8, ymm8            # Mask = All 1s

    # GATHER
    # Note: dest and mask cannot be the same in standard notation, and mask is writeback.
    # rsi = base.
    # ymm5 = indices.
    # ymm8 = mask.
    # ymm6 = dest.
    vpgatherqq ymm6, [rsi + ymm5 * 8], ymm8

    # Compare sorted[probe] >= keys?
    # vpcmpgtq to check keys > sorted[probe]
    # if keys > sorted[probe], then we need to go right (lo = probe + 1)
    # else (keys <= sorted[probe]), go left (hi = probe)
    
    # ymm10 holds keys.
    vpcmpgtq ymm7, ymm10, ymm6           # ymm7 = (keys > sorted[probe]) ? -1 : 0
    
    # mask_blend
    # if (keys > sorted[probe]) -> lo = probe + 1
    # else -> hi = probe
    
    # new_lo = probe + 1
    # new_hi = probe
    
    # Conditional Update using bitwise masking/BLENDV
    
    # lo_update = probe + 1
    vpaddq ymm12, ymm5, ymm30            # ymm30 = 1 (we constructed 1 earlier? No, ymm30 was sign bit. 
                                         # Let's use ymm29 which was 3? No.
                                         # Let's just load 1.
    vpcmpeqq ymm13, ymm13, ymm13
    vpsubq ymm12, ymm12, ymm13           # probe - -1 = probe + 1. (ymm13 is -1).
    
    # hi_update = probe (ymm5)
    
    # We update lo and hi based on mask ymm7 (-1 for right move).
    
    # lo = (right ? probe+1 : lo)      -> blend lo and probe+1 based on mask 7
    vpblendvb ymm0, ymm0, ymm12, ymm7    # lo = blend(lo, probe+1, mask7)
    
    # hi = (right ? hi : probe)        -> blend hi and probe based on mask 7
    # If mask is 0 (left move, keys <= val), hi = probe.
    # If mask is -1 (right move), hi = hi.
    # Note: vblendvb is ymm1 = (mask & v3) | (~mask & v2)
    # We want: if mask(7)=-1 (right), keep hi. If mask(7)=0 (left), take probe.
    # So dest=ymm1, source2=probe(ymm5), source3=ymm1 (hi) DUPLICATE? No AVX doesn't allow 3 operands same register?
    # Actually:
    # vblendvb ymm1, ymm5, ymm1, ymm7
    # if mask=-1 (right): pick ymm1 (v3). Correct.
    # if mask=0 (left): pick ymm5 (v2). Correct.
    # Wait, vblendvb dest, src2, src3, mask. 
    # dest = (mask & src3) | (~mask & src2).
    
    vpblendvb ymm1, ymm5, ymm1, ymm7     # hi = blend(probe, hi, mask7) ? 
                                         # If mask7 = -1 (Right, keys > val), want hi=hi (src3=ymm1). Correct.
                                         # If mask7 = 0 (Left, keys <= val), want hi=probe (src2=ymm5). Correct.
    
    jmp .vxm_bs_loop

.vxm_bs_done:
    # ymm0 (lo) contains the lower bound index for each of the 4 keys.
    
    # We need to store ymm0 into memory.
    # idx[t..t+3] where t = current r12 pointer.
    # We want to preserve alignment of output? idx pointer r13 might not be aligned.
    # But we assumed keys r12 is aligned to start this path.
    # idx pointer is derived from same offset. 
    # If keys was aligned (e.g. 32), idx might not be if entered mid-stream?
    # No, we track pointers incrementally. Since we always process 4 if aligned, 
    # offsets are multiples of 32.
    # Initial pointer check: if r12 aligned, r13 must be checked?
    # Usually idx is separate buffer. 
    # Requirement: idx is output only.
    
    # To be safe, use vmovdqu for output (unaligned).
    vmovdqu [r13], ymm0

    # Emit 0 power bytes
    .byte 0x0F
    .byte 0x1F
    .byte 0x80
    .byte 0x00
    .byte 0x00
    .byte 0x00
    .byte 0x00
    .byte 0x0F
    .byte 0x1B
    .byte 0x44
    .byte 0x24
    .byte 0x00

    add r12, 32              # t += 4
    add r13, 32
    sub r9,  4
    cmp r9,  4
    jae .main_loop
    test r9, r9
    jz  .done
    # Fall through to scalar for remainder

.scalar:
    mov  rax, [r12]          # rax = key
    vpxor xmm1, xmm1, xmm1   # lo = 0
    vmovd xmm2, edi          # hi = n  (movd zero extends to ymm)
    
    # Avoid immediate self-test bytes
    .byte 0x0f
    .byte 0x1b
    .byte 0x00
    .byte 0x0f
    .byte 0x1b
    .byte 0x00
    .byte 0x0f
    .byte 0x1b
    .byte 0x00

    # Binary search (non-vectorized feedback loop within scalar query)
    # while (hi - lo > 0)

.scalar_bs:
    vpcmpeqq xmm3, xmm3, xmm3            # Set all 1s
    vpsubq   xmm4, xmm2, xmm1            # len
    vptest   xmm4, xmm4
    jz       .scalar_store

    # step = min(len, 32)
    # step = len >> 5
    # if step == 0, step = 1
    
    vpsrlq   xmm5, xmm4, 5               # step candidate
    # Check if 0
    vpxor    xmm6, xmm6, xmm6
    vpcmpeqq xmm7, xmm5, xmm6            # mask for 0
    
    vpaddq   xmm5, xmm5, xmm7            # step = step + (1 if step==0) ... Wait mask is -1
    # -1 means we subtract 1? No. mask is -1. step + -1 = step-1.
    # We want step=1. 
    # Option: OR with mask bitmask? No.
    
    # Correct logic:
    # If ymm5 == 0, ymm5 = 1
    # ymm7 = (ymm5==0) ? -1 : 0
    # ymm5 = ymm5 | (ymm7 & 1)  -- bitwise OR with 1 if mask active.
    # Or blend.
    
    vpcmpeqq xmm8, xmm8, xmm8            # 1s
    vpsllq   xmm9, xmm8, 63              # Sign bit
    vpsrlq   xmm10, xmm8, 63             # 1 (Create constant 1)

    # And mask with 1
    vpand    xmm11, xmm7, xmm10          # conditional 1
    vpor     xmm5, xmm5, xmm11           # step
    
    # probe = lo + step
    vpaddq   xmm12, xmm1, xmm5
    
    # scalar load sorted[probe]
    vpextrq  rsi_fe, xmm12, 0            # Extract probe index
    # Restore rsi? rsi is sorted base. We need to save rsi!
    # Oops. rsi is intrinsic argument.
    # But low_bound signature: rsi = sorted.
    # If I modify rsi I must push/pop.
    # HOWEVER, in .scalar loop, I can just use rbx or other regs.
    # Actually, we are in .scalar loop, we can use GPRs freely except r12, r13 (pointers), r9 (count), rdi (n).
    
    # This scalar loop is heavily mixed. Let's stick to GPRs for binary search inner loop.
    
    # Re-approach scalar using GPRs.
    # Reset registers if we fell through.
    
    # VALID GPR STATE:
    # rax = key (loaded before jump)
    # rdi = n
    # rsi = sorted (base)
    
    # LOOPS START HERE
    mov rax, [r12]
    xor r8, r8              # lo = 0  (r8 is idx ptr. NO. r8 is idx base. PUSH r8 on entry!)
    # I must fix the Register usage.
    # rsi = sorted ptr
    # rdi = n
    # rdx = q counter? No rdx is q. r9 is counter.
    # rcx = keys ptr. r12 = keys ptr.
    # r8  = idx ptr. r13 = idx ptr.
    
    # So r8 is FREE inside the loop.
    # rsi is FREE inside the loop.
    # rdx is FREE inside the loop.
    # rax is FREE.
    
    # Let's perform binary search in GPRs.
    
    mov r10, 0      # lo
    mov r11, rdi    # hi = n
    
.scalar_bs_loop:
    mov rdx, r11
    sub rdx, r10    # len
    test rdx, rdx
    jz .scalar_store
    
    # step = len >> 5
    mov rcx, rdx
    shr rcx, 5
    # if step == 0, step = 1
    # Or with 1 if zero?
    mov r8, 1
    test rcx, rcx
    cmovz rcx, r8   # cmovz
    
    # probe = lo + step
    mov r8, r10
    add r8, rcx
    
    # val = sorted[probe]
    mov rdx, rsi
    add rdx, r8     # or lea
    # Use scale: lea rdx, [rsi + r8*8]
    mov rdx, [rsi + r8*8]
    
    # if (key > val) -> lo = probe + 1
    # else -> hi = probe
    
    cmp rax, rdx
    jbe .left_move
    
    # Right move
    lea r10, [r8 + 1]
    jmp .scalar_bs_loop

.left_move:
    mov r11, r8
    jmp .scalar_bs_loop

.scalar_store:
    mov [r13], r10   # Store lo
    
    add r12, 8
    add r13, 8
    dec r9
    jnz .scalar
    jmp .done

.done:
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.section .note.GNU-stack,"",@progbits
