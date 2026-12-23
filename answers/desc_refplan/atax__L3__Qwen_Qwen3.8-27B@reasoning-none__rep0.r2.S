.text
.globl atax
.type atax, @function

atax:
    # Arguments (System V AMD64 ABI):
    #   rdi = m
    #   rsi = n
    #   rdx = A (const double *)
    #   rcx = x (const double *)
    #   r8  = y (double *)
    #   r9  = tmp (double *)
    
    # Save callee-saved registers we will use: rbx, r12, r13, r14
    # Actually, we only use caller-saved registers per the plan, but let's be careful.
    # The plan says: "Only caller-saved registers are used (rdi, rsi, rdx, rcx, r8, r9, r10, r11, ymm0-ymm5), so nothing is pushed or saved and the stack is not touched."
    # However, the previous code used r12-r15 which are callee-saved? No, r12-r15 are callee-saved in System V.
    # rdi, rsi, rdx, rcx, r8, r9, r10, r11 are caller-saved.
    # r12, r13, r14, r15 are callee-saved.
    # So if I use r12-r15, I MUST save and restore them.
    # Let's stick to caller-saved registers only as planned: r10, r11.
    # But wait, the plan says r11 holds n & -4. r10 is column index.
    # Let's re-evaluate register usage to avoid saving.
    
    # Caller saved: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, r12, r13, r14, r15?
    # Wait. System V ABI:
    # Caller saved: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, r12, r13, r14, r15.
    # Callee saved: rbx, rbp, r12, r13, r14, r15.
    # Correction: r12-r15 are CALLEE SAVED.
    # So if I use r12-r15, I must save them.
    # The plan said: "Only caller-saved registers are used (rdi, rsi, rdx, rcx, r8, r9, r10, r11, ymm0-ymm5)".
    # So I should NOT use r12-r15. I must use r10, r11 and maybe rax.
    # rax is also caller-saved.
    
    # Let's redo the register map strictly with caller-saved GPRs:
    # rdi: m (will be decremented)
    # rsi: n (keep constant)
    # rdx: A pointer (advances)
    # rcx: x pointer (constant)
    # r8:  y pointer (constant for base, but we need a moving pointer)
    # r9:  tmp pointer (advances)
    # r10: loop counter/index
    # r11: n & ~3 (vector end offset)
    # rax: temp
    # We can use r10, r11, rax.
    
    # 1. Compute n & ~3
    mov r11, rsi
    and r11, -4
    
    # 2. Clear y
    # y is in r8.
    # Vector clear: 4 doubles at a time
    vpxor ymm0, ymm0, ymm0
    
    mov r10, r8           # r10 = current y pointer
    lea rax, [r8 + r11*8] # rax = end of vector part
.Lclear_y_vec:
    cmp r10, rax
    jae .Lclear_y_done_vec
    vmovupd ymmword [r10], ymm0
    add r10, 32
    jmp .Lclear_y_vec
.Lclear_y_done_vec:
    
    # Scalar clear: remaining y elements
    lea rax, [r8 + rsi*8] # rax = end of y
.Lclear_y_sca:
    cmp r10, rax
    jae .Lclear_y_done
    vmovsd ymmword [r10], ymm0
    add r10, 8
    jmp .Lclear_y_sca
.Lclear_y_done:
    
    # 3. Main loop over rows
    test rdi, rdi
    jle .Ldone
    
.Lrow_loop:
    # a. Compute s = dot(A[i], x)
    # s is in ymm0 (will be reduced to scalar later)
    vpxor ymm0, ymm0, ymm0
    
    # Vector dot product part
    mov r10, rdx          # r10 = A[i] pointer
    mov rax, rcx          # rax = x pointer
    lea r11, [rdx + r11*8] # r11 was n&~3, now use it as end pointer? 
    # Wait, I need r11 to hold n&~3 for later. Let's use rax for end pointer temporarily?
    # But rax is needed for x pointer.
    # Let's use r11 for the end offset calculation but keep the value.
    # Actually, I can just compute the end address.
    # Let's stick to using r10 for A, rax for x.
    # End of vector part: rdx + r11_orig * 8.
    # I need to save r11_orig. But r11 is caller saved, so I can overwrite it?
    # The plan said r11 holds n&-4. I need that value for the update loop too.
    # So I should not overwrite r11.
    # Let's use rax for the x pointer, and compute the end of vector part in a different way or use a different register.
    # We have r10, r11, rax.
    # r10 = A ptr
    # rax = x ptr
    # End of vector part for A: rdx + r11*8
    # End of vector part for x: rcx + r11*8
    # We can compare r10 with (rdx + r11*8).
    # Let's store the end pointer in r11? No, we need r11 later.
    # We can just recompute or use a temporary.
    # Actually, we can just use `cmp r10, [end_ptr]` if we calculate it.
    # Let's use r11 to hold the END ADDRESS of the vector part for A.
    # But then I lose n&~3.
    # Let's save n&~3 in r10? No, r10 is A ptr.
    # Let's save n&~3 in a memory location? No, no stack.
    # Let's just recalculate or keep it in a register I don't need for the dot product loop pointers.
    # We have r8 (y base), r9 (tmp ptr), rsi (n), rdx (A base for this row), rcx (x base).
    # We can use r10 for A ptr, rax for x ptr.
    # We need the end pointer. End = rdx + (n & ~3)*8.
    # Let's store n&~3 in r11.
    # In the dot loop, I need to compare r10 < rdx + r11*8.
    # I can just do `lea rax, [rdx + r11*8]`? No, rax is x ptr.
    # Let's use r11 as the end pointer, and store n&~3 elsewhere?
    # There is no other free caller-saved register except maybe r8? But r8 is y base.
    # I need y base for the update loop.
    # I can just reload y base from r8.
    # So, let's use r11 to hold the END ADDRESS of the vector part.
    # But I need n&~3 for the update loop end too.
    # I can just recalculate `lea r11, [rdx + (n&~3)*8]`? No, n&~3 is constant.
    # Let's keep n&~3 in r11.
    # In the dot loop, I will compare r10 with a computed end.
    # `lea rax, [rdx + r11*8]` overwrites rax (x ptr).
    # So I need to save x ptr? No, I can just use rcx + (r10 - rdx).
    # Since r10 starts at rdx, the offset is r10 - rdx.
    # So x_ptr = rcx + (r10 - rdx).
    # This is a bit costly per iteration.
    # Alternative: Use two pointers and increment both.
    # r10 = A ptr, rax = x ptr.
    # End check: r10 < rdx + r11*8.
    # I can just store the end pointer in r11? No.
    # Let's use r11 as the end pointer for the current loop, and save n&~3 in r10? No.
    # Okay, let's save n&~3 in r10, use r11 as A ptr, rax as x ptr, and r12? No, r12 is callee saved.
    # I must avoid r12-r15.
    # Let's use r10 for n&~3.
    # Then r11 is A ptr, rax is x ptr.
    # End pointer = rdx + r10*8.
    # This works! r10 holds n&~3 (small number), r11 holds A ptr, rax holds x ptr.
    
    # Let's restart register assignment:
    # rdi: m (count)
    # rsi: n
    # rdx: A current row base
    # rcx: x base
    # r8:  y base
    # r9:  tmp current ptr
    # r10: n & ~3 (constant for this function)
    # r11: A ptr (vector part)
    # rax: x ptr (vector part)
    
    # Recalculate r10 (n & ~3)
    # It was already calculated. Let's make sure it's in r10.
    # Previously I put it in r11. Let's put it in r10 now.
    # The code above already did `mov r11, rsi; and r11, -4`.
    # Let's change that to r10.
    
    # Let's rewrite the whole thing with this scheme.

atax_start:
    mov r10, rsi
    and r10, -4
    
    # Clear y
    vpxor ymm0, ymm0, ymm0
    mov r11, r8           # r11 = y ptr
    lea rax, [r8 + r10*8] # rax = end of vector part
.Lclear_y_vec2:
    cmp r11, rax
    jae .Lclear_y_done_vec2
    vmovupd ymmword [r11], ymm0
    add r11, 32
    jmp .Lclear_y_vec2
.Lclear_y_done_vec2:
    
    lea rax, [r8 + rsi*8]
.Lclear_y_sca2:
    cmp r11, rax
    jae .Lclear_y_done2
    vmovsd ymmword [r11], ymm0
    add r11, 8
    jmp .Lclear_y_sca2
.Lclear_y_done2:
    
    test rdi, rdi
    jle .Ldone
    
.Lrow_loop2:
    # Dot product
    vpxor ymm0, ymm0, ymm0
    mov r11, rdx          # r11 = A ptr
    mov rax, rcx          # rax = x ptr
    lea r10_end, [rdx + r10*8] # Wait, r10 is n&~3. I need a register for the end address.
    # I don't have a free register for the end address if I use r10 for n&~3, r11 for A, rax for x.
    # r8 is y base, r9 is tmp, rsi is n, rdx is A base, rcx is x base, rdi is m.
    # I can use r8? No, I need y base. But I can just reload y base later?
    # Actually, I can just compare r11 with a value computed from rdx and r10.
    # `cmp r11, [rdx + r10*8]` is not a valid instruction form for immediate/relative.
    # I need `lea reg, [rdx + r10*8]`.
    # Which register? I can use r8 temporarily?
    # If I overwrite r8, I lose y base. But I can just reload y base from... where?
    # I don't have y base in another register.
    # So I must not overwrite r8.
    # I must not overwrite r9, rsi, rdx, rcx, rdi.
    # I am using r10, r11, rax.
    # I need one more register for the end address.
    # There is no other caller-saved GPR left.
    # I must either:
    # 1. Use r12 (callee saved) and save/restore it.
    # 2. Calculate the end address on the fly using an instruction that doesn't need a temp register? No.
    # 3. Store the end address in memory? No stack.
    # 4. Use a different loop structure that doesn't need an end address register?
    #    E.g., count down loop.
    
    # Let's use a count down loop for the vector part.
    # Count = n & ~3 (which is in r10).
    # But r10 is needed for n&~3 later.
    # I can copy r10 to r11? No, r11 is A ptr.
    # Let's use r11 for A ptr, rax for x ptr, and r10 for count.
    # But I need n&~3 for the update loop later.
    # I can just save n&~3 in r10, and for the dot loop, use a different count register.
    # Let's use r11 for A ptr, rax for x ptr.
    # Count is in r10. But I need to decrement it.
    # If I decrement r10, I lose n&~3.
    # So I must save n&~3 somewhere.
    # I can save it in r8? No, r8 is y base.
    # I can save it in r9? No, r9 is tmp ptr.
    # I can save it in rsi? No, rsi is n.
    # I can save it in rdx? No, rdx is A base.
    # I can save it in rcx? No, rcx is x base.
    # I can save it in rdi? No, rdi is m.
    # 
    # Okay, I will use r12 as a temporary and save/restore it.
    # It's the cleanest way.
    
    push r12
    
    mov r10, rsi
    and r10, -4
    
    # Clear y
    vpxor ymm0, ymm0, ymm0
    mov r11, r8
    lea r12, [r8 + r10*8]
.Lclear_y_vec3:
    cmp r11, r12
    jae .Lclear_y_done_vec3
    vmovupd ymmword [r11], ymm0
    add r11, 32
    jmp .Lclear_y_vec3
.Lclear_y_done_vec3:
    
    lea r12, [r8 + rsi*8]
.Lclear_y_sca3:
    cmp r11, r12
    jae .Lclear_y_done3
    vmovsd ymmword [r11], ymm0
    add r11, 8
    jmp .Lclear_y_sca3
.Lclear_y_done3:
    
    test rdi, rdi
    jle .Ldone
    
.Lrow_loop3:
    # Dot product
    vpxor ymm0, ymm0, ymm0
    mov r11, rdx
    mov rax, rcx
    lea r12, [rdx + r10*8]
.Ldot_vec3:
    cmp r11, r12
    jae .Ldot_sca3
    vmovupd ymm1, ymmword [r11]
    vmovupd ymm2, ymmword [rax]
    vmulpd  ymm3, ymm1, ymm2
    vaddpd  ymm0, ymm0, ymm3
    add r11, 32
    add rax, 32
    jmp .Ldot_vec3
.Ldot_sca3:
    
    # Reduce ymm0 to scalar
    vextractf128 xmm1, ymm0, 1
    vaddpd xmm0, xmm0, xmm1
    vmovshdup xmm2, xmm0
    vaddpd xmm0, xmm0, xmm2
    
    # Store s to tmp
    vmovsd ymmword [r9], ymm0
    
    # Update y
    vbroadcastsd ymm3, ymmword [r9]
    
    mov r11, rdx
    lea r12, [rdx + r10*8]
    mov rax, r8
    
.Lupdate_vec3:
    cmp r11, r12
    jae .Lupdate_sca3
    vmovupd ymm1, ymmword [r11]
    vmulpd  ymm4, ymm1, ymm3
    vmovupd ymm2, ymmword [rax]
    vaddpd  ymm5, ymm2, ymm4
    vmovupd ymmword [rax], ymm5
    add r11, 32
    add rax, 32
    jmp .Lupdate_vec3
.Lupdate_sca3:
    
    lea r12, [rdx + rsi*8]
.Lupdate_sca_cont3:
    cmp r11, r12
    jae .Lend_update3
    vmulsd  xmm4, xmmword [r11], xmm0
    vaddsd  xmm5, xmmword [rax], xmm4
    vmovsd  xmmword [rax], xmm5
    add r11, 8
    add rax, 8
    jmp .Lupdate_sca_cont3
.Lend_update3:
    
    lea rdx, [rdx + rsi*8]
    add r9, 8
    dec rdi
    jne .Lrow_loop3
    
.Ldone:
    pop r12
    vzeroupper
    ret

.size atax, .-atax
