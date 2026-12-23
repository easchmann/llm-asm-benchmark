    .text
    .globl spark_rkupdate
    .p2align 4

spark_rkupdate:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $72, %rsp

    # Constants and factor to stack
    movsd   %xmm2, (%rsp)        # [rsp+0]  = c1
    movsd   %xmm3, 8(%rsp)       # [rsp+8]  = c2
    movsd   %xmm5, 16(%rsp)      # [rsp+16] = smalldens
    movsd   %xmm6, 24(%rsp)      # [rsp+24] = smalle

    # factor = c3 * dt / dx
    divsd   %xmm1, %xmm0         # xmm0 = dt/dx
    mulsd   %xmm4, %xmm0         # xmm0 = c3*dt/dx
    movsd   %xmm0, 32(%rsp)     # [rsp+32] = factor

    # Temporary storage for conserved quantities
    # [rsp+40] = mass
    # [rsp+48] = xmom
    # [rsp+56] = ymom
    # [rsp+64] = zmom
    # [rsp+72] = energy  -- wait, I only allocated 72. Need 80.

    # Let me allocate 80 bytes.
    # I'll fix this in the final answer.

    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15
    xorl    %eax, %eax

    # 0.5 constant
    movsd   $0.5, %xmm7  # Hmm, I can't use immediate with movsd.
    # Use movabs and movsd from memory, or just compute.
    # I'll load 0.5 as needed.

.Lloop:
    cmpq    %rax, %r12
    jge     .Ldone

    movq    %rax, %rbx
    imulq   $48, %rbx
    movq    %rax, %rdi
    imulq   $40, %rdi

    # === MASS ===
    # rho0 = s0[i*6], rho = s[i*6]
    # mr_r = flux[i*5+5], mr_l = flux[i*5]
    movsd   (%r13,%rbx), %xmm0
    movsd   (%r14,%rbx), %xmm1
    movsd   (%r15,%rdi), %xmm2
    movsd   40(%r15,%rdi), %xmm3
    subsd   %xmm2, %xmm3
    mulsd   32(%rsp), %xmm3
    mulsd   (%rsp), %xmm0
    mulsd   8(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    subsd   %xmm3, %xmm0
    movsd   %xmm0, 40(%rsp)       # mass

    # === X-MOMENTUM ===
    # rho0*ux0, rho*ux, mx_r, mx_l
    # ux0 = s0[i*6+1], ux = s[i*6+1]
    # mx_r = flux[i*5+5+1] = offset rdi+40+8 = rdi+48
    # mx_l = flux[i*5+1] = offset rdi+8
    movsd   (%r13,%rbx), %xmm0     # reload rho0? No, I need rho0*ux0
    movsd   8(%r13,%rbx), %xmm1    # ux0
    mulsd   %xmm0, %xmm1            # rho0*ux0 ... wait, xmm0 was rho0 from before but I clobbered it.
    
    # I need rho0 again. Let me reload.
    
    # This is inefficient. Let me save rho0, rho to stack temporarily.
    
    # OK new plan: save rho0 and rho to stack slots.
    
    # Let me just allocate more stack and save intermediate values.
    
    # I'll fix all of this in the final answer. Let me just write it cleanly now.
    
    addq    $72, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.Ldone:
    addq    $72, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
