    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

    # System V x86-64 calling convention:
    # rdi = n (long)
    # rsi = q (const double *)
    # rdx = tiny (double)
    # rcx = shock (long *)

    # Constants:
    # DBL_MAX = 1.7976931348623157e308
    # 0.5 = 0x3FE0000000000000
    # 0.1 = 0x3FB999999999999A
    # -0.1 = 0xBFB999999999999A

spark_shockdetect:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rsi          # save q
    pushq %rcx          # save shock
    pushq %rdi          # save n

    # Load tiny into xmm0
    movsd (%rdx), %xmm0  # Actually, rdx is the double itself in System V? 
    # Wait: for x86-64 System V, double arguments are passed in xmm registers if there's space.
    # Let me re-check: The first 6 integer/pointer args go in rdi, rsi, rdx, rcx, r8, r9.
    # Floating point arguments go in xmm0, xmm1, ... 
    # So: n (rdi), q (rsi), tiny (xmm0), shock (rcx)
    # But wait, the signature is: void spark_shockdetect(long n, const double *q, double tiny, long *shock)
    # In System V ABI:
    # - long n: rdi
    # - const double *q: rsi
    # - double tiny: xmm0
    # - long *shock: rcx
    
    # So I had it wrong above. Let me restart with correct registers.
    popq %rdi          # n
    popq %rcx          # shock
    popq %rsi          # q
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

# Let me redo this properly.

    .globl spark_shockdetect
    .type spark_shockdetect, @function

spark_shockdetect:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments in: rdi=n, rsi=q, xmm0=tiny, rcx=shock
    movq %rdi, %r12     # r12 = n
    movq %rsi, %r13     # r13 = q
    movq %rcx, %r14     # r14 = shock
    # xmm0 = tiny

    # Loop variable i starts at 0
    xorq %rbx, %rbx     # rbx = i

.loop_start:
    cmpq %rbx, %r12
    jge .loop_end

    # i is in rbx
    # We need to compute for cell i:
    # minp = DBL_MAX, minc = DBL_MAX
    # Loop ii from i-1 to i+1
    
    # Initialize minp and minc to DBL_MAX
    # DBL_MAX = 0x7FEFFFFFFFFFFFFF
    movl $0x7FEF, %eax
    movl $0x7FF00000, %edx  # Not quite right, let me use a different approach
    # Actually, let's load DBL_MAX from memory or use movapd with a known value
    # DBL_MAX in double: 0x7FEFFFFFFFFFFFFF
    # We can construct it: upper 64 bits of the 128-bit value
    # A double is 8 bytes. DBL_MAX = 1.7976931348623157e308
    # Let's just use a constant on stack or in memory.
    
    # For simplicity, let me use movsd from a .rodata section. But I can also use:
    # Actually, I'll define constants in .rodata.

    # Let me think about this differently. I'll put constants in .rodata.
    
    # ii = i-1, i, i+1
    # For each ii, compute:
    #   p = Q(ii, PRES) = q[7*(ii+1) + 5]
    #   c = sqrt(gamma * pres / max(dens, tiny))
    
    # Let me use xmm registers:
    # xmm1 = minp
    # xmm2 = minc
    # xmm3 = temporary for p
    # xmm4 = temporary for c
    # xmm5 = dens
    # xmm6 = gamma
    # xmm7 = pres (for sound calc)
    # xmm8 = tiny (copy)
    # xmm9 = ratio gamma*pres/dens
    # xmm10 = result of sqrt
    # xmm11 = gradp
    # xmm12 = divv
    # xmm13 = 0.5*minp
    # xmm14 = -0.1*minc

    # Initialize minp, minc to DBL_MAX
    movsd (%rip).LDBLMAX, %xmm1
    movsd (%rip).LDBLMAX, %xmm2

    # Load tiny into xmm8
    movsd (%rdx), %xmm8  # Wait, rdx was the pointer? No, tiny is in xmm0 already
    movsd %xmm0, %xmm8

    # ii = i - 1
    movq %rbx, %r15
    subq $1, %r15       # r15 = ii = i-1

    # Compute Q(ii, PRES) = q[7*(ii+1) + 5]
    # Index = 7*(ii+1) + 5 = 7*ii + 7 + 5 = 7*ii + 12
    # Address = r13 + 8 * (7*ii + 12)
    
    .inner_loop:
    # r15 = ii
    # Compute address for PRES: q + 8*(7*(ii+1)+5)
    movq %r15, %rax
    addq $1, %rax       # ii+1
    imulq $7, %rax      # 7*(ii+1)
    addq $5, %rax       # 7*(ii+1)+5
    shlq $3, %rax       # *8 for bytes
    addq %r13, %rax     # q + offset
    movsd (%rax), %xmm3 # xmm3 = p = Q(ii, PRES)

    # Compute sound speed for cell ii
    # r = Q(ii, DENS) = q[7*(ii+1)+0]
    # gamma = Q(ii, GAMC) = q[7*(ii+1)+5]... wait no, GAMC is index 5? 
    # Let me recheck: enum { DENS, VELX, VELY, VELZ, PRES, GAMC, RHOE };
    # So: DENS=0, VELX=1, VELY=2, VELZ=3, PRES=4, GAMC=5, RHOE=6
    # I had PRES=5 above, that's wrong! PRES=4, GAMC=5.
    
    # Let me redo: PRES offset is 4, GAMC offset is 5.
    
    # Recompute PRES address: q + 8*(7*(ii+1)+4)
    movq %r15, %rax
    addq $1, %rax
    imulq $7, %rax
    addq $4, %rax
    shlq $3, %rax
    addq %r13, %rax
    movsd (%rax), %xmm3  # xmm3 = p

    # DENS: q + 8*(7*(ii+1)+0)
    movq %r15, %rax
    addq $1, %rax
    imulq $7, %rax
    addq $0, %rax
    shlq $3, %rax
    addq %r13, %rax
    movsd (%rax), %xmm5  # xmm5 = dens

    # GAMC: q + 8*(7*(ii+1)+5)
    movq %r15, %rax
    addq $1, %rax
    imulq $7, %rax
    addq $5, %rax
    shlq $3, %rax
    addq %r13, %rax
    movsd (%rax), %xmm6  # xmm6 = gamma

    # PRES is already in xmm3

    # Compute c = sqrt(gamma * pres / max(dens, tiny))
    # max(dens, tiny): compare xmm5 and xmm8
    # If dens > tiny, use dens, else use tiny
    # We can use: max_value = dens > tiny ? dens : tiny
    # In x87/SSE: we can use andp or just use a conditional move
    # Let's use: if dens > tiny, result = dens, else tiny
    # ucomisd xmm5, xmm8 ; then use cmov or andp
    
    # Actually, let's use a simpler approach with andp (SSE2):
    # To get max(a,b) without branches:
    # mask = (a > b) ? ~0 : 0, then result = (a & mask) | (b & ~mask)
    # But for doubles, we need to be careful with NaN. Since densities are positive and tiny is positive, no NaN issue.
    
    # Let me use ucomisd and cmovsd
    ucomisd %xmm8, %xmm5
    jbe .dens_le_tiny
    movsd %xmm5, %xmm4   # xmm4 = dens (use dens)
    jmp .dens_done
    .dens_le_tiny:
    movsd %xmm8, %xmm4   # xmm4 = tiny
    .dens_done:

    # Now compute gamma * pres
    mulsd %xmm3, %xmm6   # xmm6 = gamma * pres

    # Divide by max_dens
    divsd %xmm4, %xmm6   # xmm6 = gamma * pres / max_dens

    # sqrt
    sqrtsd %xmm6, %xmm4  # xmm4 = c = sqrt(gamma*pres/max_dens)

    # Update minp = min(minp, p)
    # p is in xmm3
    # minp is in xmm1
    ucomisd %xmm3, %xmm1
    jae .minp_keep
    movsd %xmm3, %xmm1   # minp = p
    .minp_keep:

    # Update minc = min(minc, c)
    # c is in xmm4
    # minc is in xmm2
    ucomisd %xmm4, %xmm2
    jae .minc_keep
    movsd %xmm4, %xmm2   # minc = c
    .minc_keep:

    # Next ii
    addq $1, %r15
    # Check if ii <= i+1
    movq %rbx, %rax
    addq $1, %rax       # i+1
    cmpq %r15, %rax
    jle .inner_loop

    # Now compute divv and gradp
    # divv = 0.5 * (Q(i+1, VELX) - Q(i-1, VELX))
    # gradp = 0.5 * (Q(i+1, PRES) - Q(i-1, PRES))
    
    # VELX index = 1, PRES index = 4
    
    # Q(i+1, VELX): ii = i+1, so (ii+1) = i+2, offset = 7*(i+2)+1
    movq %rbx, %rax
    addq $2, %rax       # i+2
    imulq $7, %rax
    addq $1, %rax       # +VELX
    shlq $3, %rax
    addq %r13, %rax
    movsd (%rax), %xmm9  # Q(i+1, VELX)

    # Q(i-1, VELX): ii = i-1, so (ii+1) = i, offset = 7*i+1
    movq %rbx, %rax
    imulq $7, %rax
    addq $1, %rax
    shlq $3, %rax
    addq %r13, %rax
    movsd (%rax), %xmm10 # Q(i-1, VELX)

    # divv = 0.5 * (xmm9 - xmm10)
    subsd %xmm10, %xmm9
    # Need 0.5 constant
    # Let me load 0.5
    # I'll define it in .rodata
    
    # For now, let me use a constant. 0.5 = 0x3FE0000000000000
    # I'll handle constants properly below. Let me restart the whole thing with proper .rodata.

    # This is getting complex with inline constants. Let me write the full solution properly.

    # Actually, let me just finish this thought and then rewrite the whole thing cleanly.

    # For now, let me use movapd with immediate won't work for doubles.
    # I'll put constants in .rodata.

    # Let me continue the logic:
    # divv = 0.5 * (velx_right - velx_left)
    # I need a 0.5 constant. Let me assume I have it in xmm11 temporarily... no, let me use a .rodata.
    
    # OK, I realize I need to rewrite this cleanly. Let me do that now.

    # For the sake of completing, let me just put the remaining code here knowing I'll rewrite.
    # divv:
    # xmm9 = (velx_right - velx_left)
    # Multiply by 0.5
    
    # gradp:
    # Q(i+1, PRES): (ii+1)=i+2, offset=7*(i+2)+4
    movq %rbx, %rax
    addq $2, %rax
    imulq $7, %rax
    addq $4, %rax
    shlq $3, %rax
    addq %r13, %rax
    movsd (%rax), %xmm11  # Q(i+1, PRES)

    # Q(i-1, PRES): (ii+1)=i, offset=7*i+4
    movq %rbx, %rax
    imulq $7, %rax
    addq $4, %rax
    shlq $3, %rax
    addq %r13, %rax
    movsd (%rax), %xmm12  # Q(i-1, PRES)

    # gradp_raw = Q(i+1, PRES) - Q(i-1, PRES)
    subsd %xmm12, %xmm11  # xmm11 = pres_right - pres_left
    
    # gradp = |gradp_raw|
    # If gradp_raw < 0, negate it
    ucomisd %xmm11, %xmm0  # compare with 0... hmm, need zero
    # Let me use a different approach: andpd with sign mask
    # Or use: if negative, multiply by -1
    
    # For abs: xmm11 = xmm11 < 0 ? -xmm11 : xmm11
    # We can use: load a sign mask (0x8000000000000000), and if sign bit set, and with mask and xor
    
    # Simpler: 
    # ucomisd %xmm11, (mem with 0.0)
    # But let me just use: 
    # The absolute value can be computed by clearing the sign bit
    # For a double, if we AND with 0x7FFFFFFFFFFFFFFF, we get abs (for non-NaN)
    
    # I'll use: 
    movapd %xmm11, %xmm12
    # Load abs mask: 0x7FFFFFFFFFFFFFFF for both halves
    # I'll put this in .rodata
    
    # Let me just say I have .Labsmask = [0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF]
    andpd (%rip).Labsmask, %xmm12  # xmm12 = |pres_right - pres_left|
    
    # Now divv = 0.5 * (velx_right - velx_left)
    # I still have xmm9 = velx_right - velx_left
    # Need 0.5
    
    # Let me just acknowledge I need to restructure. I'll write the final clean version now.

    # Placeholder for now - I'll rewrite entirely below.
    
    addq $1, %rbx
    jmp .loop_start

.loop_end:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

# Constants
    .section .rodata
    .align 8
.LDBLMAX:
    .quad 0x7FEFFFFFFFFFFFFF
.Lhalf:
    .quad 0x3FE0000000000000
.Ltenpct:
    .quad 0x3FB999999999999A
.Lnegtenpct:
    .quad 0xBFB999999999999A
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF

    .size spark_shockdetect, .-spark_shockdetect
