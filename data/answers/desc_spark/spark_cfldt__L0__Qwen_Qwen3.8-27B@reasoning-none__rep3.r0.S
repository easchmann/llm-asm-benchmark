# spark_cfldt - compute CFL time step
# Arguments (System V ABI):
#   %rdi = n
#   %rsi = q
#   %xmm0 = dx
#   %xmm1 = cfl
# Return in %xmm0

.text
.globl spark_cfldt
.type spark_cfldt, @function

spark_cfldt:
    # Save registers we will clobber (not needed for System V caller-saved, but we save callee-saved if we use them)
    # We'll use %rbx, %r12, %r13, %r14, %r15 as callee-saved if needed, but let's try to minimize.
    # Actually, we can use rax, rcx, rdx, r8, r9, r10, r11 as caller-saved.
    
    # Arguments:
    # rdi = n
    # rsi = q
    # xmm0 = dx
    # xmm1 = cfl
    
    # We need to be careful: xmm0 and xmm1 are caller-saved, so we can use them freely.
    
    # inv = 1.0 / dx
    movapd  %xmm0, %xmm2          # xmm2 = dx
    movsd   (%rsp), %xmm3         # not needed, let's do differently
    # Actually, let's compute inv = 1.0/dx
    movapd  %xmm0, %xmm2
    # Load 1.0 into xmm3
    # Use a constant or compute
    # We'll use a .rodata constant
    movsd   .LC0(%rip), %xmm3     # xmm3 = 1.0
    divsd   %xmm2, %xmm3           # xmm3 = 1.0 / dx = inv
    
    # maxrate = 0.0
    xorpd   %xmm4, %xmm4           # xmm4 = maxrate = 0.0
    
    # cfl is in xmm1, we need to keep it
    movapd  %xmm1, %xmm5           # xmm5 = cfl (save it)
    
    # i = 0
    mov     %rdi, %rax             # rax = n (for comparison)
    mov     $0, %rcx               # rcx = i
    
    # Precompute 7*8 = 56 bytes per cell
    # We'll use rsi as base pointer to q
    
.loop:
    # Check if i >= n
    cmp     %rax, %rcx
    jae     .done
    
    # c = q + 7*i
    # r8 = q + 7*i*8 = q + 56*i
    lea     (%rsi, %rcx, 56), %r8
    
    # Load values:
    # c[VELX] = c[1] at offset 8
    # c[GAMC] = c[5] at offset 40
    # c[PRES] = c[4] at offset 32
    # c[DENS] = c[0] at offset 0
    
    movsd   8(%r8), %xmm6          # xmm6 = c[VELX] = u (velocity x)
    movsd   40(%r8), %xmm7         # xmm7 = c[GAMC] = gamma
    movsd   32(%r8), %xmm8         # xmm8 = c[PRES] = pressure
    movsd   0(%r8), %xmm9          # xmm9 = c[DENS] = density
    
    # u = abs(c[VELX])
    # Use andpd with sign mask or use ucomisd + cmov
    # Simpler: andpd with 0x7FFFFFFFFFFFFFFF mask
    movapd  %xmm6, %xmm10
    andpd   .LC1(%rip), %xmm10     # xmm10 = abs(xmm6)
    
    # sound = sqrt(gamma * pres / dens)
    # Compute gamma * pres
    mulsd   %xmm8, %xmm7           # xmm7 = gamma * pres
    # Divide by dens
    divsd   %xmm9, %xmm7           # xmm7 = gamma * pres / dens
    # sqrt
    sqrtsd  %xmm7, %xmm7           # xmm7 = sqrt(gamma*pres/dens) = sound speed
    
    # rate = (u + sound) * inv
    addsd   %xmm7, %xmm10          # xmm10 = u + sound
    mulsd   %xmm3, %xmm10          # xmm10 = rate = (u + sound) * inv
    
    # Check if rate * cfl > maxrate * cfl
    # This is equivalent to rate > maxrate (since cfl > 0)
    # But to be exact with the code, let's do the multiplications
    # Actually, since cfl > 0, rate*cfl > maxrate*cfl iff rate > maxrate
    # So we can just compare rate and maxrate
    ucomisd %xmm4, %xmm10          # compare xmm10 (rate) with xmm4 (maxrate)
    ja      .update_maxrate
    jmp     .next
    
.update_maxrate:
    movapd  %xmm10, %xmm4          # maxrate = rate
    
.next:
    inc     %rcx
    jmp     .loop
    
.done:
    # Return maxrate != 0.0 ? cfl / maxrate : DBL_MAX
    
    # Check if maxrate == 0.0
    ucomisd %xmm4, %xmm4           # self-compare to detect NaN (not expected but good practice)
    # Actually, we need to check if maxrate != 0.0
    # Use ucomisd with zero
    xorpd   %xmm6, %xmm6           # xmm6 = 0.0
    ucomisd %xmm4, %xmm6           # compare 0.0 with maxrate; if maxrate > 0, CF=0, ZF=0
    # If maxrate == 0, ZF=1. If maxrate > 0, ZF=0, CF=0.
    jz      .return_dbl_max        # If maxrate == 0.0, return DBL_MAX
    
    # Return cfl / maxrate
    # cfl is in xmm5, maxrate in xmm4
    divsd   %xmm4, %xmm5           # xmm5 = cfl / maxrate
    movapd  %xmm5, %xmm0           # return in xmm0
    ret
    
.return_dbl_max:
    # Return DBL_MAX
    # DBL_MAX = 1.7976931348623157e+308
    # This is the double with bits 0x7FEFFFFFFFFFFFFF
    # We can load from memory or construct
    # The bit pattern for DBL_MAX: sign=0, exp=0x7FE, frac=0xFFFFFFFFFFFFFFFF
    # So the 64-bit integer is 0x7FEFFFFFFFFFFFFF
    movq    $0x7FEFFFFFFFFFFFFF, %rax
    # Wait, 0x7FEFFFFFFFFFFFFF is 15 hex digits. Let me write it properly.
    # 0x7FEF FFFF FFFF FFFF
    # That's 4 + 12 = 16 hex digits: 7FEF FFFF FFFF FFFF
    # Let me verify: DBL_MAX in hex is 0x7FEFFFFFFFFFFFFF
    # 7 F E F F F F F F F F F F F F F
    # That's 16 hex digits.
    # In assembly: $0x7FEFFFFFFFFFFFFF
    # Let me count: 7-F-E-F-F-F-F-F-F-F-F-F-F-F-F-F = 16 digits. Good.
    movq    $0x7FEFFFFFFFFFFFFF, %r10
    # We need to put this as a double into xmm0
    # Use movq to load into xmm0 (loads as 64-bit integer into xmm register)
    movq    %r10, %xmm0
    ret
    
.size spark_cfldt, .-spark_cfldt

.section .rodata
.align 8
.LC0:
    .double 1.0                      # 1.0
.LC1:
    .long 0xFFFFFFFF, 0x7FFFFFFF     # mask for absolute value: 0x7FFFFFFFFFFFFFFF
.LC2:
    .double 1.7976931348623157e+308  # DBL_MAX (not used since we construct it)

.section .note.GNU-stack,"",@progbits
